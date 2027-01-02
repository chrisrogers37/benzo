import SwiftUI

struct DiagnosticView: View {
    @ObservedObject var viewModel: BenzoViewModel
    let sleepAssertions: SleepAssertionsViewModel
    @State private var settingsExpanded = false
    @State private var profiles: ProfileReading?
    @State private var profileReadFailed = false
    @State private var settingsRetry = 0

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
                case .failure(let error):
                    Text(sleepFailureMessage(error))
                        .foregroundColor(BenzoTheme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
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
                LastChangeView(viewModel: viewModel)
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
            DisclosureGroup(isExpanded: $settingsExpanded) {
                if let profiles {
                    ProfileReadings(reading: profiles).padding(.bottom, 14)
                } else if profileReadFailed {
                    currentSettings.padding(.bottom, 14)
                } else {
                    loading.padding(.bottom, 14)
                }
            } label: { row("Current settings", "slider.horizontal.3") }
            .task(id: settingsExpanded ? settingsRetry : nil) {
                profileReadFailed = false
                profiles = settingsExpanded && viewModel.needsRecovery ? viewModel.lockedStartupReading : nil
                guard settingsExpanded else { return }
                let reading = try? await viewModel.readProfiles()
                guard !Task.isCancelled else { return }
                profiles = reading
                profileReadFailed = reading == nil
            }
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
                if !devices.isEmpty {
                    Text("USB names reported by macOS can include built-in hardware. Being listed doesn’t mean a device kept your Mac awake.")
                        .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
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
            HStack {
                Text("Settings by power source unavailable.")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button { settingsRetry += 1 } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(PaperButton(.icon))
                .accessibilityLabel("Refresh settings")
            }
            switch viewModel.observedSettings {
            case .idle, .loading: loading
            case .failure: Text("Could not read settings.").foregroundColor(BenzoTheme.errorText)
            case .success(let settings):
                if settings.isEmpty {
                    Text("No settings reported.")
                } else if let date = viewModel.observedSettingsDate {
                    Text("Earlier reading for the power source in use on \(date.formatted(date: .abbreviated, time: .shortened))")
                        .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(settings) { setting in
                    ReportLine(setting.displayName, setting.displayValue)
                }
                if !settings.isEmpty {
                    DisclosureGroup("Technical details") {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(settings) { setting in
                                Text(setting.actualValue == nil ? "\(setting.key) · Not reported" : setting.rawDetail)
                            }
                        }
                        .font(BenzoTheme.mono).foregroundColor(BenzoTheme.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled).padding(.top, 6)
                    }
                    .font(BenzoTheme.small)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sleepFailureMessage(_ error: DiagnosticReadError) -> String {
        switch error {
        case .unsupportedFormat: return "History unavailable. Benzo doesn’t recognize this log format."
        case .malformedFormat: return "History unavailable. Benzo couldn’t verify the log entries."
        case .incompleteCapture: return "History unavailable. The log was incomplete."
        case .commandFailed: return "macOS didn’t return sleep history. Try refreshing."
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

struct EarlierAccessView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Earlier access needs review", systemImage: "lock")
                .font(BenzoTheme.heading).accessibilityAddTraits(.isHeader)
            Text("The last check found a file where older Benzo versions granted power access to Mac administrators.")
            Text(BenzoPaths.sudoers).font(BenzoTheme.mono).textSelection(.enabled)
            Text("Ask an administrator to identify this rule and confirm no earlier session or other account still relies on it.")
            Text("The steps to check and remove it are in Benzo’s README on GitHub, under “Access from earlier versions”.")
            PaperRule()
            Text("Keep your settings and backup").font(BenzoTheme.heading)
            Text("The file’s contents are unverified. Keep the rule and backup in place until reviewed. Changing folder permissions alone won’t unlock Benzo.")
                .foregroundColor(BenzoTheme.textMuted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct EarlierSettingsView: View {
    let review: EarlierSettingsReview

    private var ruleStatus: String {
        switch review.rule {
        case .legacyRulePresent: return "File present"
        case .noLegacyRule: return "File not found"
        case .unknown: return "Unknown"
        }
    }

    var body: some View {
        let sources = review.reading.snapshot.profiles
        let count = review.saved.count
        VStack(alignment: .leading, spacing: 12) {
            Text(review.allSavedMatch ? "Saved values match" :
                 review.hasDifferences ? "Review the differences" : "Some values unavailable")
                .font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text("The earlier backup covers \(count) of \(ManagedKey.allCases.count) settings. It doesn’t identify a power source or prove what was restored.")
            ForEach(sources, id: \.self) { source in
                let compared = review.comparable(source)
                ReportLine(source.title, compared == 0 ? "No overlap" : "\(review.matches(source)) of \(compared) match")
                if compared < count {
                    Text(count - compared == 1 ? "One saved value unavailable on \(source.name)." :
                         "\(count - compared) saved values unavailable on \(source.name).")
                        .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                }
            }
            DisclosureGroup("Compare settings") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(review.reading.date.formatted(date: .abbreviated, time: .shortened))
                        .foregroundColor(BenzoTheme.textMuted)
                    ForEach(ManagedKey.allCases, id: \.self) { key in
                        let cell = ManagedCell(profile: .ac, key: key)
                        PaperRule()
                        Text(cell.displayName).font(BenzoTheme.heading).accessibilityAddTraits(.isHeader)
                        ReportLine("Earlier backup", review.saved[key].map { cell.formatted($0) } ?? "Not saved")
                        ForEach(sources, id: \.self) { source in
                            let current = review.reading.snapshot.value(for: .init(profile: source, key: key))
                            ReportLine(source.title, current.map { cell.formatted($0) } ?? "Not reported")
                        }
                    }
                }
                .padding(.top, 8).font(BenzoTheme.small)
            }
            PaperRule()
            ReportLine("Saved active switch", review.active.map { $0 ? "On" : "Off" } ?? "Unknown")
            ReportLine("Earlier access rule", ruleStatus)
            Text("Power controls stay locked")
                .font(BenzoTheme.heading).accessibilityAddTraits(.isHeader)
            Text(review.rule == .legacyRulePresent
                 ? "An administrator needs to review the old access rule separately. Keep the backup and folder permissions intact."
                 : "The backup and folder need review before power changes are available. Keep both intact.")
            DisclosureGroup("Folder and access details") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("The Benzo folder has mode 0755. New recovery records require 0700. Changing the mode alone cannot resolve earlier access.")
                    Text("~/Library/Application Support/Benzo/original-pmset.json").font(BenzoTheme.mono)
                    Text("/private/etc/sudoers.d/benzo").font(BenzoTheme.mono)
                    Text("Only the file location was checked. Benzo hasn’t verified the rule’s contents or effect.")
                }
                .textSelection(.enabled).font(BenzoTheme.small).padding(.top, 8)
            }
            Text("Keeping your settings leaves power, permissions and the backup untouched.")
                .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct RecoveryFolderNotice: View {
    @ObservedObject var viewModel: BenzoViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Earlier changes unknown", systemImage: "lock")
                .font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text(viewModel.controlState.message)
            Text("~/Library/Application Support/Benzo")
                .font(BenzoTheme.mono).foregroundColor(BenzoTheme.textMuted).textSelection(.enabled)
            Text("Benzo can’t tell if earlier changes need restoring. Power controls are locked.")
            Text("Leave the folder and its permissions unchanged. Share this message with support. You can still use Diagnostics.")
                .foregroundColor(BenzoTheme.textMuted)
        }
        .lineSpacing(2)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct LastChangeView: View {
    @ObservedObject var viewModel: BenzoViewModel
    private var summary: SettingsSessionSummary { viewModel.settingsSessionSummary }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if viewModel.folderIssue != nil {
                RecoveryFolderNotice(viewModel: viewModel)
            } else {
                Text(summary.status).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                if summary.phase == .needsReview {
                    if viewModel.needsRecovery { Text(viewModel.controlState.message) }
                    Text("Leave the recovery record in place. Review recovery from the home screen before changing settings.")
                        .foregroundColor(BenzoTheme.textMuted)
                }
            }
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
