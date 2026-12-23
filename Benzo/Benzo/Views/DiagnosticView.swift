import SwiftUI

struct DiagnosticView: View {
    @ObservedObject var viewModel: BenzoViewModel
    let sleepAssertions: SleepAssertionsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    NightShiftSymbol(name: "moon")
                    Text("Last sleep").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("From macOS").font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                    Button(action: viewModel.refreshSleepHistory) {
                        Image(systemName: "arrow.clockwise").font(BenzoTheme.small)
                    }
                    .buttonStyle(PaperButton(.icon))
                    .accessibilityLabel("Refresh sleep history")
                    .disabled(viewModel.sleepData.isLoading)
                }
                switch viewModel.sleepData {
                case .idle, .loading: loading
                case .failure(let error): Text(sleepFailureMessage(error)).foregroundColor(BenzoTheme.errorText)
                case .success(let data):
                    if let session = data.sessions.first {
                        sleepEntry(session)
                    } else {
                        Text("No sleep sessions reported.")
                    }
                    if let wake = data.lastWake {
                        if wake.pairedSleepID == nil || wake.pairedSleepID != data.sessions.first?.id {
                            separateWake(wake)
                        }
                    } else {
                        Text("No wake reported.")
                    }
                }
            }
            .padding(.vertical, 14)
            PaperRule(strong: true)
            SleepAssertionsPanel(model: sleepAssertions)
            PaperRule()
            DisclosureGroup {
                LastChangeView(summary: viewModel.settingsSessionSummary)
            } label: { row("Last change", "arrow.counterclockwise") }
            if case .success(let data) = viewModel.sleepData {
                PaperRule()
                DisclosureGroup {
                    let previous = data.sessions.dropFirst()
                    if previous.isEmpty {
                        Text("No earlier sleep sessions reported.").padding(.bottom, 14)
                    } else {
                        ForEach(previous) { session in
                            VStack(alignment: .leading, spacing: 8) { sleepEntry(session) }
                                .padding(.vertical, 10)
                        }
                    }
                } label: { row("Sleep history", "clock") }
            }
            PaperRule()
            DisclosureGroup {
                devices.padding(.bottom, 14)
            } label: { row("Connected devices", "laptopcomputer") }
            PaperRule()
            DisclosureGroup {
                currentSettings.padding(.bottom, 14)
            } label: { row("Current settings", "slider.horizontal.3") }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            viewModel.loadDiagnostics()
            sleepAssertions.setDiagnosticsVisible(true)
        }
        .onDisappear { sleepAssertions.setDiagnosticsVisible(false) }
    }

    private func row(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(BenzoTheme.heading)
            .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
    }

    @ViewBuilder
    private func sleepEntry(_ session: SleepSession) -> some View {
        ReportLine("Sleep", date(session.sleepTime))
        if let wake = session.pairedWake {
            ReportLine("Wake", date(wake.date))
            reason(wake)
            if let duration = session.formattedDuration {
                ReportLine("Reported interval", duration)
            }
            if let sleep = session.batteryAtSleep, let wake = session.batteryAtWake, let delta = session.batteryDelta {
                ReportLine("Battery", "\(sleep)% → \(wake)% (\(delta > 0 ? "+" : "")\(delta)%)")
            }
        } else {
            Text("No matching wake reported.")
        }
    }

    private func separateWake(_ wake: ReportedWake) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PaperRule()
            Text("Last reported wake").font(BenzoTheme.heading)
            ReportLine(wake.kind == .darkWake ? "Maintenance wake" : "Wake", date(wake.date))
            reason(wake)
            Text(wake.pairedSleepID == nil ? "Sleep not paired in this report." : "Paired with an earlier sleep in this report.")
                .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
        }
    }

    @ViewBuilder
    private func reason(_ wake: ReportedWake) -> some View {
        ReportLine("Wake reason", wake.displayReason)
        if let raw = wake.reason, raw != wake.displayReason {
            Text(raw).font(BenzoTheme.mono).foregroundColor(BenzoTheme.textMuted)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .textSelection(.enabled)
        }
    }

    private func date(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    private var loading: some View {
        HStack {
            ProgressView().controlSize(.small)
            Text("Loading…")
        }
        .accessibilityElement(children: .combine)
    }

    private var devices: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch viewModel.usbDevices {
            case .idle, .loading: loading
            case .failure(let error): Text(usbFailureMessage(error)).foregroundColor(BenzoTheme.errorText)
            case .success(let devices):
                if devices.isEmpty {
                    Text("No USB devices reported.")
                }
                ForEach(devices) { device in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(device.name).fontWeight(.semibold)
                        if let power = device.power {
                            Text("\(power.label): \(power.value)").foregroundColor(BenzoTheme.textMuted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                if devices.contains(where: { $0.power != nil }) {
                    Text("Reported requirements or allocations only. Actual power use isn’t measured.")
                        .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var currentSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch viewModel.observedSettings {
            case .idle, .loading: loading
            case .failure: Text("Could not read settings.").foregroundColor(BenzoTheme.errorText)
            case .success(let settings):
                ForEach(settings) { setting in
                    VStack(alignment: .leading, spacing: 4) {
                        ReportLine(setting.displayName, setting.displayValue)
                        Text(setting.rawDetail).font(BenzoTheme.mono).foregroundColor(BenzoTheme.textMuted)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text(settings.isEmpty ? "No settings reported." : "Current values reported by macOS.")
                    .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sleepFailureMessage(_ error: DiagnosticReadError) -> String {
        switch error {
        case .unsupportedFormat: return "Sleep history format is unsupported."
        case .malformedFormat: return "Could not interpret sleep history."
        case .incompleteCapture: return "Sleep history was incomplete."
        case .commandFailed: return "Could not read sleep history."
        }
    }

    private func usbFailureMessage(_ error: DiagnosticReadError) -> String {
        switch error {
        case .unsupportedFormat: return "USB reporting is unavailable on this Mac."
        case .malformedFormat: return "Could not interpret the USB report."
        case .incompleteCapture: return "The USB report was incomplete."
        case .commandFailed: return "Could not read USB devices."
        }
    }
}

struct LastChangeView: View {
    let summary: SettingsSessionSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(summary.status).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            if let date = summary.date {
                let label = summary.phase == .active ? "Last verified" : "Session closed"
                ReportLine(label, date.formatted(date: .abbreviated, time: .shortened))
            }
            ForEach(summary.settings) { item in
                let cell = item.cell
                VStack(alignment: .leading, spacing: 7) {
                    PaperRule()
                    Text("\(cell.displayName) · \(cell.profile.name)").font(BenzoTheme.heading)
                    ReportLine("Original", cell.formatted(item.original, raw: true))
                    ReportLine("Last recorded", cell.formatted(item.recorded, raw: true))
                }.accessibilityElement(children: .combine)
            }
            if let request = summary.sleepRequest {
                ReportLine("Sleep request", requestLabel(request))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
    }

    private func requestLabel(_ request: SettingsSessionSummary.Request) -> String {
        switch request {
        case .pending: return "Pending"
        case .sent: return "Sent"
        case .failed: return "Failed"
        case .notRun: return "Not run"
        case .unknown: return "Unknown"
        }
    }
}
