import Foundation

struct DiagnosticService {
    let reader: any ReadCommandRunning

    func fetchSleepAssertions() async -> Result<SleepAssertions, DiagnosticReadError> {
        let outcome = await reader.run(.sleepAssertions)
        guard outcome.termination == .exited(0), outcome.directChildStopped, outcome.stderr.isEmpty else {
            return .failure(.commandFailed(outcome))
        }
        guard outcome.outputComplete, !outcome.outputTruncated else { return .failure(.incompleteCapture(outcome)) }
        return SleepAssertions.parse(outcome.stdout)
    }

    func fetchSleepData() async -> Result<SleepReadPayload, DiagnosticReadError> {
        await read(.sleepLog).flatMap(Self.parseSleepLog)
    }

    func fetchUSBDevices() async -> Result<[USBDevice], DiagnosticReadError> {
        let discovery = await read(.profilerDataTypes).flatMap(Self.parseUSBReportFormat)
        switch discovery {
        case .failure(let error): return .failure(error)
        case .success(let format):
            return await read(format.command).flatMap { Self.parseUSBDevices($0, expectedFormat: format) }
        }
    }

    func readObservedSettings() async -> Result<[ObservedSetting], DiagnosticReadError> {
        await read(.currentSettings).flatMap(Self.parseObservedSettings)
    }

    private func read(_ command: ReadCommand) async -> Result<String, DiagnosticReadError> {
        let outcome = await reader.run(command)
        guard outcome.termination == .exited(0) else { return .failure(.commandFailed(outcome)) }
        guard outcome.outputComplete, !outcome.outputTruncated else { return .failure(.incompleteCapture(outcome)) }
        guard let output = String(data: outcome.stdout, encoding: .utf8) else { return .failure(.malformedFormat) }
        return .success(output)
    }

    // MARK: - Pure parsers

    /// Supports timestamped pmset Sleep/Wake records and known non-event domains.
    /// Headers or arbitrary text alone cannot establish that no events were reported.
    static func parseSleepLog(_ log: String) -> Result<SleepReadPayload, DiagnosticReadError> {
        var sessions: [SleepSession] = []
        var candidate: Int?
        var previousDate: Date?
        var lastWake: ReportedWake?
        var recognizedRecord = false
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        formatter.isLenient = false

        for line in log.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(maxSplits: 3, whereSeparator: { $0.isWhitespace })
            // A bare event without an offset or message breaks the pairing chain.
            // Keep the surrounding records without inventing an interval.
            if parts.count == 3,
               trimmed.wholeMatch(of: #/\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\s+(?:Sleep|Wake|DarkWake)/#) != nil {
                candidate = nil
                continue
            }
            let body = parts.count == 4 ? String(parts[3]) : ""
            let domain = body.split(whereSeparator: { $0.isWhitespace }).first.map(String.init)
            let sleepCandidate = domain == "Sleep"
            let wakeCandidate = domain == "DarkWake" || (domain == "Wake" && !body.hasPrefix("Wake Requests"))
            let knownOtherDomain = ["Assertions", "Kernel", "PM", "Wake", "Notification", "Start", "Summary"].contains(domain ?? "")
            let looksLikeEvent = ["Entering Sleep", "Wake from", "\tSleep\t", "\tWake\t", "\tDarkWake\t"]
                .contains(where: { trimmed.contains($0) })
            guard sleepCandidate || wakeCandidate || knownOtherDomain || looksLikeEvent else { continue }
            guard parts.count == 4,
                  let date = formatter.date(from: parts.prefix(3).joined(separator: " ")) else {
                return .failure(.malformedFormat)
            }
            guard sleepCandidate || wakeCandidate || knownOtherDomain else { return .failure(.unsupportedFormat) }
            // A recognized event domain still needs the supported event message. Never
            // discard a malformed candidate and present the remaining sessions as complete.
            if sleepCandidate && !trimmed.contains("Entering Sleep state") {
                return .failure(.unsupportedFormat)
            }
            if wakeCandidate && !trimmed.contains("Wake from") {
                return .failure(.unsupportedFormat)
            }
            recognizedRecord = true
            if let previousDate, date < previousDate { candidate = nil }
            previousDate = date

            var battery: Int?
            if let range = trimmed.range(of: "Charge:") {
                let charge = trimmed[range.upperBound...].drop(while: { $0.isWhitespace })
                let digits = charge.prefix(while: { $0.isASCII && $0.isNumber })
                guard let value = Int(digits), (0...100).contains(value),
                      charge.dropFirst(digits.count).first.map({ $0 == "%" || $0.isWhitespace }) ?? true else {
                    return .failure(.malformedFormat)
                }
                battery = value
            }
            if sleepCandidate {
                if sessions.count == 5 { sessions.removeFirst() }
                sessions.append(SleepSession(sleepTime: date, batteryAtSleep: battery, wake: nil))
                candidate = sessions.indices.last
            } else if wakeCandidate {
                let kind: ReportedWake.Kind = domain == "DarkWake" ? .darkWake : .fullWake
                let reason = extractWakeReason(from: body)
                let pairedIndex = candidate.flatMap { index in
                    kind == .fullWake && date > sessions[index].sleepTime ? index : nil
                }
                let wake = ReportedWake(date: date, kind: kind, reason: reason,
                                        battery: battery, pairedSleepID: pairedIndex.map { sessions[$0].id })
                if let pairedIndex { sessions[pairedIndex].wake = wake }
                if kind == .fullWake { candidate = nil }
                lastWake = wake
            }
        }
        guard recognizedRecord else { return .failure(.unsupportedFormat) }
        return .success(SleepReadPayload(sessions: Array(sessions.reversed()), lastWake: lastWake))
    }

    static func parseUSBReportFormat(_ listing: String) -> Result<USBReportFormat, DiagnosticReadError> {
        let advertised = Set(listing.components(separatedBy: .newlines).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        })
        if advertised.contains(USBReportFormat.host.rawValue) { return .success(.host) }
        if advertised.contains(USBReportFormat.legacy.rawValue) { return .success(.legacy) }
        return .failure(.unsupportedFormat)
    }

    static func parseUSBDevices(_ json: String, expectedFormat: USBReportFormat? = nil) -> Result<[USBDevice], DiagnosticReadError> {
        guard let root = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
            return .failure(.malformedFormat)
        }
        let formats = USBReportFormat.allCases.filter { root[$0.rawValue] != nil }
        // A response must match the requested format, and cannot mix reports.
        guard formats.count == 1, let format = formats.first,
              expectedFormat == nil || expectedFormat == format else { return .failure(.unsupportedFormat) }
        guard let buses = root[format.rawValue] as? [[String: Any]] else { return .failure(.malformedFormat) }
        var devices: [USBDevice] = []
        do {
            for bus in buses {
                try collectUSBDevices(from: bus, format: format, depth: 0, into: &devices)
            }
        } catch let error as DiagnosticReadError {
            return .failure(error)
        } catch {
            return .failure(.malformedFormat)
        }
        return .success(devices)
    }

    static func parseObservedSettings(_ output: String) -> Result<[ObservedSetting], DiagnosticReadError> {
        let keys = SleepSetting.allCases.flatMap(\.pmsetKeys)
        var values: [String: String] = [:]
        for line in output.components(separatedBy: .newlines) {
            let parts = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard let key = parts.first, keys.contains(key) else { continue }
            guard parts.count == 2, values[key] == nil,
                  parts[1].allSatisfy({ $0.isASCII && $0.isNumber }) else { return .failure(.malformedFormat) }
            values[key] = parts[1]
        }
        guard !values.isEmpty else { return .failure(.unsupportedFormat) }
        return .success(keys.map { ObservedSetting(key: $0, actualValue: values[$0]) })
    }

    // MARK: - Parser helpers

    private static func extractWakeReason(from line: String) -> String? {
        guard let range = line.range(of: "due to ") else { return nil }
        var reason = line[range.upperBound...].prefix(while: { $0 != "\t" })
        // pmset can append power-source and battery metadata to the wake message.
        for delimiter in [": Using ", " - Using ", " Using ", " Charge:"] {
            if let end = reason.range(of: delimiter) { reason = reason[..<end.lowerBound] }
        }
        let token = reason.trimmingCharacters(in: .whitespaces)
        return token.isEmpty ? nil : token
    }

    private static func collectUSBDevices(from node: [String: Any], format: USBReportFormat,
                                          depth: Int, into devices: inout [USBDevice]) throws {
        // Bound traversal even for an otherwise valid but deeply nested JSON capture.
        guard depth <= 64, let name = node["_name"] as? String,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DiagnosticReadError.malformedFormat
        }
        let fields: [String]
        switch format {
        case .legacy: fields = ["manufacturer", "vendor_id", "product_id", "bus_power_used"]
        case .host: fields = ["Driver", "USBKeyHardwareType", "USBDeviceKeyVendorID", "USBDeviceKeyVendorName", "USBDeviceKeyProductID", "USBDeviceKeyPowerAllocation"]
        }
        for key in fields where node[key] != nil {
            guard let value = node[key] as? String,
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw DiagnosticReadError.malformedFormat
            }
        }

        switch format {
        case .legacy:
            let hasIdentity = node["manufacturer"] != nil || node["vendor_id"] != nil || node["product_id"] != nil
            guard depth == 0 || hasIdentity else { throw DiagnosticReadError.unsupportedFormat }
            if hasIdentity {
                let power = (node["bus_power_used"] as? String).map { USBPowerReport.requiredCurrent(milliamps: $0) }
                devices.append(USBDevice(name: name, power: power))
            } else if node["bus_power_used"] != nil {
                throw DiagnosticReadError.malformedFormat
            }
        case .host:
            let hasVendor = node["USBDeviceKeyVendorID"] != nil
            let hasProduct = node["USBDeviceKeyProductID"] != nil
            if hasVendor || hasProduct {
                guard hasVendor && hasProduct else { throw DiagnosticReadError.malformedFormat }
                let power = (node["USBDeviceKeyPowerAllocation"] as? String).map(USBPowerReport.allocatedPower)
                devices.append(USBDevice(name: name, power: power))
            } else {
                // HardwareType is also Built-in on real hubs, so it alone cannot
                // identify a bus. Only a root controller without device fields is a bus.
                guard depth == 0, node["Driver"] != nil, node["USBKeyHardwareType"] != nil,
                      node["USBDeviceKeyVendorName"] == nil, node["USBDeviceKeyPowerAllocation"] == nil else {
                    throw DiagnosticReadError.unsupportedFormat
                }
            }
        }
        if let rawItems = node["_items"] {
            guard let items = rawItems as? [[String: Any]] else { throw DiagnosticReadError.malformedFormat }
            for item in items {
                try collectUSBDevices(from: item, format: format, depth: depth + 1, into: &devices)
            }
        }
    }
}
