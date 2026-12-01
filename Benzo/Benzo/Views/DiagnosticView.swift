import SwiftUI
import AppKit

struct DiagnosticView: View {
    @ObservedObject var viewModel: BenzoViewModel
    let sleepAssertions: SleepAssertionsViewModel
    let maximumContentHeight: () -> CGFloat
    let onBack: () -> Void
    @FocusState private var backFocused: Bool
    @AccessibilityFocusState private var backAccessibilityFocused: Bool
    @State private var scrollMarker = NSView(frame: .zero)
    @State private var heightLimit: CGFloat = 600
    @State private var headerHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            header
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: DiagnosticHeaderHeightKey.self, value: geometry.size.height)
                    }
                }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SleepAssertionsPanel(model: sleepAssertions)
                    lastSleepPanel
                    lastChangePanel
                    sleepSessionsPanel
                    usbDevicesPanel
                    observedSettingsPanel
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    DiagnosticScrollMarker(view: scrollMarker)
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxHeight: min(400, max(0, heightLimit - headerHeight)))
            .focusable()
            .accessibilityLabel("Diagnostic results")
            .onMoveCommand { direction in
                switch direction {
                case .up: scrollDiagnostics(down: false)
                case .down: scrollDiagnostics(down: true)
                default: break
                }
            }
            .onCommand(#selector(NSResponder.scrollPageUp(_:))) {
                scrollDiagnostics(down: false, page: true)
            }
            .onCommand(#selector(NSResponder.scrollPageDown(_:))) {
                scrollDiagnostics(down: true, page: true)
            }
            .onCommand(#selector(NSResponder.pageUp(_:))) {
                scrollDiagnostics(down: false, page: true)
            }
            .onCommand(#selector(NSResponder.pageDown(_:))) {
                scrollDiagnostics(down: true, page: true)
            }
        }
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
        .background(BenzoTheme.surface)
        .onPreferenceChange(DiagnosticHeaderHeightKey.self) { headerHeight = $0 }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            heightLimit = maximumContentHeight()
        }
        .onAppear {
            heightLimit = maximumContentHeight()
            viewModel.loadDiagnostics()
            sleepAssertions.setDiagnosticsVisible(true)
            backFocused = true
            backAccessibilityFocused = true
        }
        .onDisappear { sleepAssertions.setDiagnosticsVisible(false) }
    }

    private func scrollDiagnostics(down: Bool, page: Bool = false) {
        guard let scroll = scrollMarker.enclosingScrollView,
              let document = scroll.documentView else { return }
        let clip = scroll.contentView
        let line = max(scroll.verticalLineScroll, 1)
        let distance = page ? max(clip.bounds.height - scroll.verticalPageScroll, line) : line
        let direction: CGFloat = (down == document.isFlipped) ? 1 : -1
        var proposed = clip.bounds
        proposed.origin.y += direction * distance
        // The hosted scroll view did not move for the standard responder scroll actions.
        // Constrain the clip bounds so short content and either document orientation stay valid.
        clip.scroll(to: clip.constrainBoundsRect(proposed).origin)
        scroll.reflectScrolledClipView(clip)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Button(action: onBack) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Back")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundColor(BenzoTheme.accentControl)
            }
            .buttonStyle(.plain)
            .focused($backFocused)
            .accessibilityFocused($backAccessibilityFocused)
            .overlay {
                RoundedRectangle(cornerRadius: 3)
                    .stroke(backFocused ? BenzoTheme.accentControl : .clear, lineWidth: 2)
                    .padding(-3)
                    .allowsHitTesting(false)
            }

            Spacer()

            Text("Diagnostics")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(BenzoTheme.text)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            // Balance the back button width
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .semibold))
                Text("Back")
                    .font(.system(size: 11, weight: .medium))
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(BenzoTheme.surface)
        .overlay(alignment: .bottom) {
            Divider().opacity(0.5)
        }
    }

    // MARK: - Sleep and settings recap

    private var lastSleepPanel: some View {
        panelContainer(title: "Last Sleep", trailing: {
            Button("Refresh", action: viewModel.refreshSleepHistory)
                .controlSize(.small)
                .accessibilityLabel("Refresh sleep history")
                .disabled(viewModel.sleepData.isLoading)
        }) {
            switch viewModel.sleepData {
            case .idle, .loading:
                loadingRow
            case .failure(let error):
                emptyRow(sleepFailureMessage(error))
            case .success(let data):
                if let session = data.sessions.first {
                    sleepSessionRow(session)
                } else {
                    emptyRow("No sleep sessions reported")
                }

                if let wake = data.lastWake {
                    if wake.pairedSleepID == nil || wake.pairedSleepID != data.sessions.first?.id {
                        independentWakeRow(wake)
                    }
                } else {
                    emptyRow("No wake reported")
                }
            }
        }
    }

    private func independentWakeRow(_ wake: ReportedWake) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Last reported wake").fontWeight(.medium)
            Text("\(wake.kind == .darkWake ? "DarkWake (maintenance wake)" : "Wake") · \(formatDate(wake.date))")
            Text(wakeReasonText(wake))
            if wake.pairedSleepID == nil {
                Text("Sleep not paired in this report")
            } else {
                Text("Paired with an earlier sleep in this report")
            }
        }
        .font(.system(size: 11))
        .foregroundColor(BenzoTheme.text)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private var lastChangePanel: some View {
        let summary = viewModel.settingsSessionSummary
        return panelContainer(title: "Last Change") {
            switch summary.phase {
            case .checking: emptyRow("Checking settings session…")
            case .applying: emptyRow("Applying settings…")
            case .restoring: emptyRow("Restoring settings…")
            case .none: emptyRow("No settings session recorded")
            case .active:
                emptyRow(summary.date.map { "Last verified: \(formatDate($0))" } ?? "Last verified")
            case .resolved:
                if let date = summary.date { emptyRow("Session closed: \(formatDate(date))") }
                if summary.settings.isEmpty {
                    emptyRow("No recorded changes")
                } else if summary.settings.allSatisfy({ $0.recorded == $0.original }) {
                    emptyRow("Recorded values match originals")
                } else {
                    emptyRow("Recorded differences")
                }
            case .needsReview: emptyRow("Review required")
            }
            ForEach(summary.settings) { item in
                VStack(alignment: .leading, spacing: 3) {
                    let name = ObservedSetting(key: item.cell.key.rawValue, actualValue: nil).displayName
                    Text("\(item.cell.profile.title) · \(name)")
                        .fontWeight(.medium)
                        .foregroundColor(BenzoTheme.text)
                    Text("Original: \(item.original) · Last recorded: \(item.recorded.map(String.init) ?? "Not recorded")")
                        .foregroundColor(BenzoTheme.textMuted)
                }
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
            if let request = summary.sleepRequest {
                switch request {
                case .pending: emptyRow("Sleep request: Pending")
                case .sent: emptyRow("Sleep request: Sent")
                case .failed: emptyRow("Sleep request: Failed")
                case .notRun: emptyRow("Sleep request: Not run")
                case .unknown: emptyRow("Sleep request: Unknown")
                }
            }
        }
    }

    private var sleepSessionsPanel: some View {
        panelContainer(title: "Recent Sleep Sessions") {
            switch viewModel.sleepData {
            case .idle, .loading:
                loadingRow
            case .failure(let error):
                emptyRow(sleepFailureMessage(error))
            case .success(let data):
                if data.sessions.isEmpty {
                    emptyRow("No sleep sessions reported")
                } else {
                    ForEach(data.sessions) { session in sleepSessionRow(session) }
                }
            }
        }
    }

    private func sleepSessionRow(_ session: SleepSession) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Sleep reported: \(formatDate(session.sleepTime))")
                .fontWeight(.medium)
                .foregroundColor(BenzoTheme.text)
            if let wake = session.wake {
                Text("Wake reported: \(formatDate(wake.date))")
                    .fontWeight(.medium)
                    .foregroundColor(BenzoTheme.text)
                if let duration = session.formattedDuration { Text(duration) }
                Text(wakeReasonText(wake))
            } else {
                Text("Wake not paired in this report")
            }
            if let sleep = session.batteryAtSleep, let wake = session.batteryAtWake, let delta = session.batteryDelta {
                Text("\(sleep)% → \(wake)% (\(delta > 0 ? "+" : "")\(delta)%)")
                    .font(.system(size: 11, design: .monospaced))
            }
        }
        .font(.system(size: 11))
        .foregroundColor(BenzoTheme.textMuted)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func wakeReasonText(_ wake: ReportedWake) -> String {
        wake.reason.map { "macOS wake reason: \($0)" } ?? "Wake reason not reported"
    }

    private func sleepFailureMessage(_ error: DiagnosticReadError) -> String {
        switch error {
        case .unsupportedFormat: return "Sleep history format is unsupported"
        case .malformedFormat: return "Could not interpret sleep history"
        case .incompleteCapture: return "Sleep history was incomplete"
        case .commandFailed: return "Could not read sleep history"
        }
    }

    // MARK: - USB Devices

    private var usbDevicesPanel: some View {
        panelContainer(title: "Connected USB Devices") {
            switch viewModel.usbDevices {
            case .idle, .loading:
                loadingRow
            case .failure(let error):
                emptyRow(usbFailureMessage(error))
            case .success(let devices):
                if devices.isEmpty {
                    emptyRow("No USB devices reported")
                } else {
                    ForEach(devices) { device in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(device.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(BenzoTheme.text)
                                .fixedSize(horizontal: false, vertical: true)
                            if let power = device.power {
                                Text("\(power.label): \(power.value)")
                                    .font(.system(size: 11))
                                    .foregroundColor(BenzoTheme.textMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                    }
                    if devices.contains(where: { $0.power != nil }) {
                        emptyRow("Reported requirements or allocations, not measured power use.")
                    }
                }
            }
        }
    }

    // MARK: - Current Settings

    private var observedSettingsPanel: some View {
        panelContainer(title: "Current Settings") {
            switch viewModel.observedSettings {
            case .idle, .loading:
                loadingRow
            case .failure:
                emptyRow("Could not read settings")
            case .success(let settings):
                ForEach(settings) { setting in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .top, spacing: 8) {
                            Text(setting.displayName)
                                .foregroundColor(BenzoTheme.text)
                            Spacer(minLength: 4)
                            Text(setting.displayValue)
                                .foregroundColor(BenzoTheme.textMuted)
                                .multilineTextAlignment(.trailing)
                        }
                        .font(.system(size: 11))
                        Text(setting.rawDetail)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(BenzoTheme.textMuted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                }
                Text("Current values reported by macOS.")
                    .font(.system(size: 11))
                    .foregroundColor(BenzoTheme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
            }
        }
    }

    // MARK: - Helpers

    private func panelContainer<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        panelContainer(title: title, trailing: { EmptyView() }, content: content)
    }

    private func panelContainer<Trailing: View, Content: View>(
        title: String, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(BenzoTheme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                trailing()
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 6)

            content()
        }
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Divider().opacity(0.3)
        }
    }

    private var loadingRow: some View {
        HStack {
            ProgressView()
                .scaleEffect(0.6)
            Text("Loading...")
                .font(.system(size: 11))
                .foregroundColor(BenzoTheme.textMuted)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func emptyRow(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundColor(BenzoTheme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }

    private func usbFailureMessage(_ error: DiagnosticReadError) -> String {
        switch error {
        case .unsupportedFormat: return "USB reporting is unavailable on this Mac"
        case .malformedFormat: return "Could not interpret the USB report"
        case .incompleteCapture: return "The USB report was incomplete"
        case .commandFailed: return "Could not read USB devices"
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, h:mm a"
        return formatter.string(from: date)
    }
}

private struct DiagnosticHeaderHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// Resolve the existing scroll view from its content rather than replacing its layout.
private struct DiagnosticScrollMarker: NSViewRepresentable {
    let view: NSView

    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
