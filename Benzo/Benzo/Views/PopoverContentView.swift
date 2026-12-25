import SwiftUI
import AppKit

struct PopoverContentView: View {
    @ObservedObject var viewModel: BenzoViewModel
    @ObservedObject var updates: UpdateViewModel
    let sleepAssertions: SleepAssertionsViewModel
    let maximumContentHeight: () -> CGFloat

    private enum Control: Hashable { case back, diagnostics, change, power, menu, access }
    @State private var earlier: EarlierSettingsReview?
    @State private var keptCurrent = false
    @State private var earlierRuleReported = false
    @State private var checkingEarlier = true
    @State private var returnTo: Control?
    @State private var setupOrigin: Control = .menu
    @FocusState private var focus: Control?
    @AccessibilityFocusState private var voiceFocus: Control?

    private var title: String? {
        if viewModel.showHelperSetup { return "Power access" }
        if viewModel.showDiagnostics { return "Diagnostics" }
        switch viewModel.panel {
        case .home: return nil
        case .power:
            if viewModel.folderIssue == .permissions(0o755) {
                return earlierRuleReported ? "Access review" : "Earlier settings"
            }
            if viewModel.folderIssue != nil { return "Recovery folder" }
            return viewModel.needsRecovery ? "Recovery required" : "Power settings"
        case .suggestions: return "Suggestions"
        case .preview: return "Review changes"
        case .lastChange: return "Last change"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            BoundedPopoverScroll(maximumHeight: { max(1, maximumContentHeight() - 58) }) {
                VStack(alignment: .leading, spacing: 0) {
                    FooterView(updates: updates)
                    if let error = viewModel.errorMessage {
                        Text(error).foregroundColor(BenzoTheme.errorText)
                            .padding(.vertical, 12)
                    }
                    content
                }
                // A legacy scroller already occupies part of the trailing gutter.
                // Let it share that margin while leaving room for the focus ring.
                .frame(maxWidth: BenzoTheme.width - 2 * BenzoTheme.inset, alignment: .leading)
                .padding(.leading, BenzoTheme.inset)
                .padding(.trailing, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(title)
        }
        .font(BenzoTheme.body)
        .foregroundColor(BenzoTheme.text)
        .tint(BenzoTheme.accentControl)
        .frame(width: BenzoTheme.width)
        .background(BenzoTheme.surface)
        .onChange(of: viewModel.folderIssue) { _ in
            keptCurrent = false
            earlierRuleReported = false
        }
        .onChange(of: title) { value in
            updates.cancelCheck()
            let next = returnTo ?? (value == nil ? nil : .back)
            returnTo = nil
            focus = next
            voiceFocus = next
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if let title {
                    Button(action: back) { Image(systemName: "chevron.left").font(BenzoTheme.small) }
                        .buttonStyle(PaperButton(.icon))
                        .accessibilityLabel("Back")
                        .focused($focus, equals: .back)
                        .accessibilityFocused($voiceFocus, equals: .back)
                    Text(title).font(BenzoTheme.heading).lineLimit(1).minimumScaleFactor(0.82)
                        .frame(maxWidth: .infinity)
                        .accessibilityAddTraits(.isHeader)
                } else {
                    BenzoWordmark()
                    Spacer()
                }
                // Account permission persists when the settings session is Off.
                if !viewModel.showHelperSetup {
                    MasterToggleView(viewModel: viewModel).padding(.horizontal, 8)
                }
                if viewModel.showDiagnostics || viewModel.showHelperSetup {
                    Color.clear.frame(width: 30, height: 30)
                } else {
                    BenzoMenu(viewModel: viewModel, updates: updates, onSetup: { showAccess(from: .menu) })
                        .focused($focus, equals: .menu)
                        .accessibilityFocused($voiceFocus, equals: .menu)
                }
            }
            .frame(height: 57)
            PaperRule(strong: title == nil)
        }
        .padding(.horizontal, BenzoTheme.inset)
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.showHelperSetup {
            SetupView(viewModel: viewModel, onBack: back)
        } else if viewModel.showDiagnostics {
            DiagnosticView(viewModel: viewModel, sleepAssertions: sleepAssertions)
        } else {
            switch viewModel.panel {
            case .home: home
            case .power where viewModel.folderIssue != nil:
                VStack(alignment: .leading, spacing: 14) {
                    if earlierRuleReported && viewModel.folderIssue == .permissions(0o755) {
                        EarlierAccessView()
                        diagnosticsButton(.primary)
                        Button("Compare earlier settings again") { earlierRuleReported = false }
                            .buttonStyle(PaperButton(.link))
                            .frame(maxWidth: .infinity)
                    } else if checkingEarlier && viewModel.folderIssue == .permissions(0o755) {
                        ProgressView("Comparing earlier settings…").controlSize(.small)
                        diagnosticsButton(.primary)
                    } else if let earlier, viewModel.folderIssue == .permissions(0o755) {
                        EarlierSettingsView(review: earlier)
                        Button("Keep current settings") {
                            keptCurrent = true
                            earlierRuleReported = earlier.rule == .legacyRulePresent
                            back()
                        }
                        .buttonStyle(PaperButton())
                        .accessibilityHint("Return home without changing settings, permissions or the backup.")
                        diagnosticsButton(.secondary)
                    } else {
                        RecoveryFolderNotice(viewModel: viewModel)
                        if let reading = viewModel.lockedStartupReading {
                            DisclosureGroup("Settings at launch") {
                                ProfileReadings(reading: reading).padding(.top, 10)
                            }
                        }
                        diagnosticsButton(.primary)
                        Button("Check again") { Task { await viewModel.reconcile() } }
                            .buttonStyle(PaperButton(.link))
                            .accessibilityHint("Retry recovery verification")
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 18)
                .task(id: viewModel.folderIssue) {
                    guard !earlierRuleReported else { return }
                    checkingEarlier = true
                    earlier = nil
                    let result = await viewModel.earlierSettings()
                    if !Task.isCancelled {
                        earlier = result
                        checkingEarlier = false
                    }
                }
                .onDisappear {
                    earlier = nil
                    checkingEarlier = true
                }
            case .power, .suggestions, .preview:
                PowerSettingsView(viewModel: viewModel) {
                    Button(viewModel.hasHelperAccess ? "Manage power access" : "Review power access") {
                        showAccess(from: .access)
                    }
                    .buttonStyle(PaperButton(viewModel.hasHelperAccess ? .link : .secondary))
                    .disabled(viewModel.sleepRequestInFlight)
                    .focused($focus, equals: .access)
                    .accessibilityFocused($voiceFocus, equals: .access)
                    .frame(maxWidth: .infinity)
                }
            case .lastChange:
                LastChangeView(viewModel: viewModel)
                Button("Done", action: back)
                    .buttonStyle(PaperButton())
                    .padding(.bottom, 18)
            }
        }
    }

    private func showAccess(from origin: Control) {
        setupOrigin = origin
        viewModel.showHelperSetup = true
        Task { await viewModel.refreshHelperReadiness() }
    }

    private func back() {
        if viewModel.showHelperSetup {
            let inlineAccess = viewModel.panel == .preview ? !viewModel.hasHelperAccess :
                (viewModel.panel == .power && (viewModel.needsSleepAccessUpdate || viewModel.needsRecovery || !viewModel.hasHelperAccess))
            returnTo = inlineAccess ? setupOrigin : .menu
            viewModel.showHelperSetup = false
        } else if viewModel.showDiagnostics {
            returnTo = .diagnostics
            viewModel.returnFromDiagnostics()
        } else if viewModel.panel == .preview {
            viewModel.panel = .suggestions
        } else if viewModel.panel == .suggestions {
            viewModel.panel = .power
        } else {
            returnTo = viewModel.panel == .lastChange ? .change : .power
            viewModel.panel = .home
        }
    }

    private var home: some View {
        VStack(spacing: 0) {
            if viewModel.sleepRemainingSeconds != nil {
                SleepNowButton(viewModel: viewModel, onCancel: {
                    focus = .power
                    voiceFocus = .power
                })
                .padding(.top, 14)
            }
            if let sleep = viewModel.lastSleep {
                LastSleepReport(session: sleep)
            } else if viewModel.sleepRemainingSeconds == nil {
                NightShiftCover {
                    HStack(spacing: 4) {
                        Text("Let your\nMac sleep.")
                            .font(.system(size: 32, weight: .heavy))
                            .tracking(-1.4)
                            .lineLimit(2).minimumScaleFactor(0.8)
                            .accessibilityLabel("Let your Mac sleep.")
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        SleepIllustration(width: 114)
                    }
                }
                .padding(.vertical, 14)
            }

            if viewModel.lastSleep != nil || ![.none, .checking].contains(viewModel.settingsSessionSummary.phase) {
                Button { viewModel.panel = .lastChange } label: {
                    HStack(spacing: 7) {
                        ReportLine("Last change", viewModel.changeStatus)
                        Image(systemName: "chevron.right").font(.system(size: 10)).accessibilityHidden(true)
                    }
                    .frame(minHeight: 46).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($focus, equals: .change)
                .accessibilityFocused($voiceFocus, equals: .change)
            }

            if viewModel.isActive, let message = viewModel.sleepMessage {
                Text(message).foregroundColor(BenzoTheme.textMuted).padding(.bottom, 12)
            }

            if viewModel.folderIssue != nil {
                if earlierRuleReported {
                    Text("Your settings are unchanged. An administrator needs to review the old access rule.")
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 14)
                    powerButton(.primary)
                    diagnosticsButton(.link).padding(.top, 6)
                } else {
                    Text(keptCurrent ? "Benzo kept your settings and backup. The recovery folder still needs review."
                                     : "Power is locked until Benzo can verify its recovery folder.")
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 14)
                    diagnosticsButton(.primary)
                    powerButton(.link).padding(.top, 6)
                }
            } else if viewModel.needsRecovery || viewModel.isActive {
                powerButton(.primary)
                diagnosticsButton(.link).padding(.top, 6)
            } else {
                if viewModel.lastSleep == nil {
                    Text("Check sleep history and see which apps are asking your Mac to stay awake. No setup needed.")
                        .lineSpacing(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 14)
                }
                diagnosticsButton(.primary)
                powerButton(.secondary).padding(.top, 10)
            }
        }
        .padding(.bottom, 12)
    }

    private func diagnosticsButton(_ style: PaperButton.Kind) -> some View {
        Button { viewModel.showDiagnostics = true } label: {
            HStack {
                Text(viewModel.lastSleep == nil ? "View diagnostics" : "Open diagnostics")
                Image(systemName: "arrow.right").accessibilityHidden(true)
            }
        }
        .buttonStyle(PaperButton(style))
        .focused($focus, equals: .diagnostics)
        .accessibilityFocused($voiceFocus, equals: .diagnostics)
    }

    private func powerButton(_ style: PaperButton.Kind) -> some View {
        Button {
            viewModel.panel = .power
            if viewModel.controlState == .off { Task { await viewModel.refreshProfiles() } }
        } label: {
            if viewModel.folderIssue != nil {
                Label(earlierRuleReported ? "Review old access" :
                      viewModel.folderIssue == .permissions(0o755) ? "Review earlier settings" : "Review folder issue",
                      systemImage: "exclamationmark.triangle")
            } else {
                Label(viewModel.needsRecovery ? "Review recovery" : viewModel.isActive ? "Power settings" : "View current settings",
                      systemImage: viewModel.needsRecovery ? "exclamationmark.triangle" : "slider.horizontal.3")
            }
        }
        .buttonStyle(PaperButton(style))
        .focused($focus, equals: .power)
        .accessibilityFocused($voiceFocus, equals: .power)
    }
}

private struct LastSleepReport: View {
    let session: SleepSession

    private var dateRange: String {
        let date = session.sleepTime
        let start = date.formatted(.dateTime.month(.abbreviated).day())
        guard let end = session.pairedWake?.date,
              !Calendar.current.isDate(date, inSameDayAs: end) else { return start }
        let sameMonth = Calendar.current.isDate(date, equalTo: end, toGranularity: .month)
        return start + " – " + (sameMonth ? end.formatted(.dateTime.day()) : end.formatted(.dateTime.month(.abbreviated).day()))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("LAST SLEEP").accessibilityAddTraits(.isHeader)
                Spacer()
                Image(systemName: "moon").accessibilityHidden(true)
                Text(dateRange.uppercased())
            }
            .font(BenzoTheme.caption)
            .tracking(0.5).padding(.top, 11)

            NightShiftCover {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let wake = session.pairedWake {
                            let minutes = Int(wake.date.timeIntervalSince(session.sleepTime)) / 60
                            let interval = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
                            duration(minutes)
                                .accessibilityLabel("Reported interval, \(interval)")
                            Text("\(time(session.sleepTime)) → \(time(wake.date))")
                                .font(BenzoTheme.mono)
                                .accessibilityLabel("Reported sleep at \(time(session.sleepTime)), wake at \(time(wake.date))")
                        } else {
                            Text(time(session.sleepTime)).font(BenzoTheme.title)
                            Text("No matching wake reported.").font(BenzoTheme.small)
                        }
                    }
                    Spacer(minLength: 0)
                    SleepIllustration()
                }
            }
            .padding(.vertical, 11)

            GeometryReader { size in
                Path { line in
                    line.move(to: CGPoint(x: 0, y: 0.5))
                    line.addLine(to: CGPoint(x: size.size.width, y: 0.5))
                }
                .stroke(BenzoTheme.text, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            }
            .frame(height: 1).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "laptopcomputer").accessibilityHidden(true)
                ReportLine("Wake reason", session.pairedWake?.displayReason ?? "No paired wake")
            }
            .padding(.vertical, 12)
            PaperRule(strong: true)
        }
    }

    private func duration(_ minutes: Int) -> some View {
        let big = Font.system(size: 47, weight: .bold)
        let small = Font.system(size: 31, weight: .bold)
        let hours = Text("\(minutes / 60)").font(big)
        let remainder = Text("\(minutes % 60)").font(big)
        return Text("\(hours)\(Text("h").font(small)) \(remainder)\(Text("m").font(small))")
            .tracking(-1.2).lineLimit(1).minimumScaleFactor(0.55)
    }

    private func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}
/// Keep short panels compact while letting long setup, update and recovery
/// content scroll within the display that owns the status item.
private struct BoundedPopoverScroll<Content: View>: View {
    let maximumHeight: () -> CGFloat
    @ViewBuilder let content: Content
    @State private var naturalHeight: CGFloat = 320
    @State private var heightLimit: CGFloat = 600
    @State private var scrollMarker = NSView(frame: .zero)

    var body: some View {
        ScrollView(.vertical) {
            content
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: PopoverHeightKey.self, value: geometry.size.height)
                    }
                }
                .background {
                    PopoverScrollMarker(view: scrollMarker)
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
        }
        .frame(width: BenzoTheme.width, height: min(naturalHeight, heightLimit))
        .background(BenzoTheme.surface)
        .onPreferenceChange(PopoverHeightKey.self) { measured in
            if measured > 0, abs(measured - naturalHeight) > 0.5 { naturalHeight = measured }
        }
        .onAppear { heightLimit = maximumHeight() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            heightLimit = maximumHeight()
        }
        // A focusable ancestor passes its focus to every custom button style.
        // Keep the keyboard scroll target beside the content instead.
        .background {
            if naturalHeight > heightLimit {
                Color.clear.focusable().accessibilityLabel("Scroll Benzo content")
            }
        }
        .accessibilityLabel("Benzo content")
        .onMoveCommand { direction in
            if direction == .up { scroll(down: false) }
            if direction == .down { scroll(down: true) }
        }
        .onCommand(#selector(NSResponder.scrollPageUp(_:))) { scroll(down: false, page: true) }
        .onCommand(#selector(NSResponder.scrollPageDown(_:))) { scroll(down: true, page: true) }
        .onCommand(#selector(NSResponder.pageUp(_:))) { scroll(down: false, page: true) }
        .onCommand(#selector(NSResponder.pageDown(_:))) { scroll(down: true, page: true) }
    }

    private func scroll(down: Bool, page: Bool = false) {
        guard let scroll = scrollMarker.enclosingScrollView,
              let document = scroll.documentView else { return }
        let clip = scroll.contentView
        let line = max(scroll.verticalLineScroll, 1)
        let distance = page ? max(clip.bounds.height - scroll.verticalPageScroll, line) : line
        var proposed = clip.bounds
        proposed.origin.y += (down == document.isFlipped ? 1 : -1) * distance
        clip.scroll(to: clip.constrainBoundsRect(proposed).origin)
        scroll.reflectScrolledClipView(clip)
    }
}

private struct PopoverHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct PopoverScrollMarker: NSViewRepresentable {
    let view: NSView
    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
