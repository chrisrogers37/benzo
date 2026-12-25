import Foundation

// Drive older integration scenarios through the same preview and confirmation
// as a normal user. The application has no single-step apply/restore toggle.
extension BenzoViewModel {
    func toggleMaster() async {
        if isActive || sleepRequestInFlight {
            await revertToDefaults()
        } else if controlState == .off {
            panel = .suggestions
            panel = .preview
            if let review = presentedReview { await confirmChanges(review) }
        }
    }
}

final class FakePreferences: PreferenceStoring {
    var values: [String: Any] = [:]
    var writes: [String] = []
    func object(forKey key: String) -> Any? { values[key] }
    func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
    func set(_ value: Any?, forKey key: String) { writes.append(key); values[key] = value }
}

final class FakeClock: BenzoClock {
    var now = Date(timeIntervalSince1970: 1_700_000_000)
}

final class FakeLoginItem: LoginItemClient {
    var isEnabled = false
    var calls: [String] = []
    var error: Error?
    func register() throws { calls.append("register"); if let error { throw error } }
    func unregister() throws { calls.append("unregister"); if let error { throw error } }
}

@MainActor
final class FakeHelperSetup: HelperSetupClient {
    var readiness: HelperReadiness = .ready
    var supportsSleep = true
    var registrationResult: HelperReadiness = .requiresApproval
    var authorizationResult: HelperReadiness = .ready
    var replacementResult: HelperReadiness = .ready
    var removalResult: HelperReadiness = .notInstalled
    var error: Error?
    var calls: [String] = []
    var refreshHandler: (() async -> HelperReadiness)?
    var replacementHandler: (() async throws -> HelperReadiness)?
    var removalHandler: (() async throws -> HelperReadiness)?
    func refresh() async -> HelperReadiness {
        calls.append("refresh")
        return await refreshHandler?() ?? readiness
    }
    func register() async throws -> HelperReadiness {
        calls.append("register")
        if let error { throw error }
        readiness = registrationResult
        return readiness
    }
    func authorizeCurrentAccount() async throws -> HelperReadiness {
        calls.append("authorize")
        if let error { throw error }
        readiness = authorizationResult
        return readiness
    }
    func replace() async throws -> HelperReadiness {
        calls.append("replace")
        if let error { throw error }
        if let replacementHandler {
            readiness = try await replacementHandler()
            return readiness
        }
        readiness = replacementResult
        return readiness
    }
    func remove() async throws -> HelperReadiness {
        calls.append("remove")
        if let error { throw error }
        if let removalHandler {
            readiness = try await removalHandler()
            return readiness
        }
        readiness = removalResult
        return readiness
    }
    func openApprovalSettings() { calls.append("openSettings") }
}

final class IntegrationRecoveryStore: RecoveryStoring {
    var journal: RecoveryJournal?
    var sleepIntent: SleepIntent?
    var sleepCommitError: Error?
    var sleepEvents: [String] = []
    var fence: ExecutionFence?
    var receipt: RecoveryJournal?
    var legacy: Data?
    var error: Error?
    var lockCalls = 0
    var journalCommits = 0
    func acquireLock() throws { lockCalls += 1; if let error { throw error } }
    func loadJournal() throws -> RecoveryJournal? { if let error { throw error }; return journal }
    func commitJournal(_ journal: RecoveryJournal) throws {
        if let error { throw error }
        self.journal = journal
        journalCommits += 1
    }
    func saveResolvedReceipt(_ journal: RecoveryJournal) throws { if let error { throw error }; receipt = journal }
    func loadFence() throws -> ExecutionFence? { if let error { throw error }; return fence }
    func commitFence(_ fence: ExecutionFence) throws { if let error { throw error }; self.fence = fence }
    func loadLegacyEvidence() throws -> Data? { if let error { throw error }; return legacy }
    func loadSleepIntent() throws -> SleepIntent? { if let error { throw error }; return sleepIntent }
    func commitSleepIntent(_ intent: SleepIntent) throws {
        if let sleepCommitError { throw sleepCommitError }
        sleepIntent = intent
        sleepEvents.append(intent.acknowledged ? "ack" : (intent.terminal == nil ? "intent" : "terminal"))
    }
}

final class IntegrationRecoveryTransport: RecoveryCommanding {
    var sleepRequests: [PowerSleepRequest] = []
    var sleepReconciliations = 0
    var sleepAcks = 0
    var sleepOutcome: PowerSleepReceiptOutcome? = .completed(exitStatus: 0)
    var reconciledSleepOutcome: PowerSleepReceiptOutcome? = .completed(exitStatus: 0)
    var sleepAckError: Error?
    var beforePrepareSleep: (() async -> Void)?
    var beforeSendSleep: (() async -> Void)?
    var beforeSleepAck: (() -> Void)?
    func prepareSleep(operationID: UUID, bootID: String) async throws -> PowerSleepRequest {
        await beforePrepareSleep?()
        return PowerSleepRequest(grantEpoch: UUID(), sequence: 1, requestID: UUID(), operationID: operationID,
            bootID: UUID(uuidString: bootID)!, expiresAtContinuousTicks: 1000)
    }
    func sendSleep(_ request: PowerSleepRequest) async -> PowerSleepReceipt? {
        sleepRequests.append(request)
        await beforeSendSleep?()
        return sleepOutcome.map { PowerSleepReceipt(request: request, outcome: $0) }
    }
    func reconcileSleep(_ request: PowerSleepRequest) async -> PowerSleepReceipt? {
        sleepReconciliations += 1
        return reconciledSleepOutcome.map { PowerSleepReceipt(request: request, outcome: $0) }
    }
    func acknowledgeSleep(_ request: PowerSleepRequest) async throws {
        sleepAcks += 1
        beforeSleepAck?()
        if let sleepAckError { throw sleepAckError }
    }
    struct Write: Equatable { let cell: ManagedCell; let value: Int }
    var writes: [Write] = []
    var batteryValues: [String: Int]?
    var captureCalls = 0
    var captureError: Error?
    var beforeCapture: (() async throws -> Void)?
    var writeOutcome: RecoveryWriteOutcome = .completed(status: 0)
    var values: [String: Int] = ["hibernatemode": 3, "standby": 1, "autopoweroff": 1,
                                "powernap": 1, "tcpkeepalive": 1, "proximitywake": 1, "womp": 1]
    func capture() async throws -> ProfileSnapshot {
        captureCalls += 1
        try await beforeCapture?()
        if let captureError { throw captureError }
        func source(_ profile: PowerProfile, _ rows: [String: Int]) -> String {
            profile.title + ":\n" + rows.keys.sorted().map { " \($0) \(rows[$0]!)" }.joined(separator: "\n")
        }
        var raw = source(.ac, values)
        if let batteryValues { raw += "\n" + source(.battery, batteryValues) }
        return try ProfileSnapshot(parsing: raw)
    }
    func preflightWrite() async throws {}
    func write(cell: ManagedCell, value: Int, expectedValue: Int, operationID: UUID, bootID: String) async -> RecoveryWriteOutcome {
        writes.append(Write(cell: cell, value: value))
        if case .completed(status: 0) = writeOutcome {
            if cell.profile == .battery { batteryValues?[cell.key.rawValue] = value }
            else { values[cell.key.rawValue] = value }
        }
        return writeOutcome
    }
}

/// In-memory boundaries only. Never selects a live adapter, standard preferences,
/// process execution, ServiceManagement, or actual application termination.
@MainActor
final class FakeDependencies {
    let scheduler = FakeSleepScheduler()
    let store = IntegrationRecoveryStore()
    let transport = IntegrationRecoveryTransport()
    let preferences = FakePreferences()

    // Existing apply, recovery and timer scenarios exercise the older four-option selection.
    init(previousSelection: Bool = true) {
        if previousSelection {
            preferences.values[BenzoPreferenceKey.settingStates] = [
                SleepSetting.hibernateMode.rawValue: true, SleepSetting.disableProximityWake.rawValue: true
            ]
        }
    }
    let login = FakeLoginItem()
    let helperSetup = FakeHelperSetup()
    var permissionObservation: PermissionObservation = .noLegacyRule
    var permissionObservations = 0
    var diagnosticCalls = 0
    var terminationCalls = 0
    var mainQueue: [@MainActor () -> Void] = []
    var backgroundQueue: [() async -> Void] = []
    var sleepResult: Result<SleepReadPayload, DiagnosticReadError> = .success(SleepReadPayload(sessions: [], lastWake: nil))
    var usbResult: Result<[USBDevice], DiagnosticReadError> = .success([])
    var settingsResult: Result<[ObservedSetting], DiagnosticReadError> = .success([])
    private(set) var coordinator: OperationCoordinator!

    func makeViewModel(startupPolicy: BenzoStartupPolicy = .manual) -> BenzoViewModel {
        coordinator = OperationCoordinator(
            store: store, transport: transport, uid: 501,
            hostID: "99999999-9999-4999-8999-999999999999",
            bootID: { "11111111-1111-4111-8111-111111111111" },
            now: { Date(timeIntervalSince1970: 1_700_000_000) },
            legacyActive: { self.preferences.bool(forKey: BenzoPreferenceKey.isActive) },
            legacyRule: { self.permissionObservation }
        )
        let dependencies = BenzoDependencies(
            coordinator: coordinator,
            sleepScheduler: scheduler,
            preferences: preferences,
            loginItem: login,
            helperSetup: helperSetup,
            observePermission: { self.permissionObservations += 1; return self.permissionObservation },
            readEarlierSettings: {
                guard let data = self.store.legacy else { throw RecoveryEvidenceError.invalid("No earlier settings") }
                return data
            },
            fetchSleepData: { self.diagnosticCalls += 1; return self.sleepResult },
            fetchUSBDevices: { self.diagnosticCalls += 1; return self.usbResult },
            readObservedSettings: { self.diagnosticCalls += 1; return self.settingsResult },
            runInBackground: { self.backgroundQueue.append($0) },
            runOnMain: { self.mainQueue.append($0) },
            terminate: { self.terminationCalls += 1 }
        )
        return BenzoViewModel(dependencies: dependencies, startupPolicy: startupPolicy)
    }

    func runBackgroundQueue() async {
        let pending = backgroundQueue
        backgroundQueue = []
        for work in pending { await work() }
    }
    func runMainQueue() {
        let pending = mainQueue
        mainQueue = []
        pending.forEach { $0() }
    }
}

final class FakeReadCommandRunner: ReadCommandRunning {
    var calls: [ReadCommand] = []
    var outcome = CommandOutcome(stdout: Data(), stderr: Data(), termination: .exited(0), outputComplete: true, outputTruncated: false, directChildStopped: true)
    var outcomes: [CommandOutcome] = []
    func run(_ command: ReadCommand) async -> CommandOutcome {
        calls.append(command)
        return outcomes.isEmpty ? outcome : outcomes.removeFirst()
    }
}

/// GitHub metadata only. No network, credentials, app launch or privileged boundaries.
func releaseFixture(_ overrides: [String: Any] = [:]) throws -> Data {
    var release: [String: Any] = [
        "tag_name": "v0.10.0", "draft": false, "prerelease": false,
        "published_at": "2026-11-04T12:00:00Z",
        "html_url": "https://attacker.invalid/not-used",
        "assets": [["name": "Benzo-0.10.0.dmg", "state": "uploaded", "size": 624510]],
    ]
    release.merge(overrides) { _, new in new }
    return try JSONSerialization.data(withJSONObject: release)
}

func releaseResponse(status: Int = 200) -> HTTPURLResponse {
    HTTPURLResponse(url: URL(string: "https://api.github.com/repos/chrisrogers37/benzo/releases/latest")!,
                    statusCode: status, httpVersion: nil, headerFields: nil)!
}

@MainActor
final class FakeSleepScheduler: SleepScheduling {
    struct Scheduled {
        let date: TimeInterval
        let action: @MainActor () -> Void
        var canceled = false
    }
    var now: TimeInterval = 1000
    var callbacks: [Scheduled] = []
    func schedule(after seconds: TimeInterval, _ action: @escaping @MainActor () -> Void) -> SleepCancellation {
        let index = callbacks.count
        callbacks.append(Scheduled(date: now + seconds, action: action))
        return SleepCancellation { self.callbacks[index].canceled = true }
    }
    func advance(seconds: Int) {
        for _ in 0..<seconds {
            now += 1
            let due = callbacks.indices.filter { !callbacks[$0].canceled && callbacks[$0].date <= now }
            for index in due { callbacks[index].canceled = true; callbacks[index].action() }
        }
    }
}
