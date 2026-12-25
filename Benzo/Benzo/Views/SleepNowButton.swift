import SwiftUI

struct SleepNowButton: View {
    @ObservedObject var viewModel: BenzoViewModel
    var onCancel: (() -> Void)?
    @State private var showTimerPicker = false
    @State private var returnToTimer = false
    @FocusState private var focus: Control?
    @AccessibilityFocusState private var voiceFocus: Control?
    private enum Control: Hashable { case sleep, timer, cancel, preset(Int) }

    var body: some View {
        let enabled = viewModel.canSleep
        VStack(spacing: 9) {
            if let seconds = viewModel.sleepRemainingSeconds {
                countdown(seconds)
            } else {
                HStack(spacing: 0) {
                    Button(action: viewModel.sleepNow) {
                        Label(viewModel.sleepRequestInFlight ? "Requesting sleep…" : "Sleep now", systemImage: "moon")
                    }
                    .focused($focus, equals: .sleep)
                    .accessibilityFocused($voiceFocus, equals: .sleep)
                    .help(viewModel.sleepDisabledReason ?? "Send a sleep request using the applied settings")
                    Rectangle()
                        .fill(enabled ? BenzoTheme.onPink : BenzoTheme.border)
                        .frame(width: 1, height: 24)
                        .accessibilityHidden(true)
                    Button {
                        if showTimerPicker { closePicker() } else { showTimerPicker = true }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "clock")
                            Text("Timer")
                            Image(systemName: showTimerPicker ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10))
                        }
                    }
                    .frame(width: 108)
                    .keyboardShortcut(showTimerPicker ? .cancelAction : nil)
                    .accessibilityLabel("Sleep timer")
                    .accessibilityValue(showTimerPicker ? "Expanded" : "Collapsed")
                    .focused($focus, equals: .timer)
                    .accessibilityFocused($voiceFocus, equals: .timer)
                    .help(viewModel.sleepDisabledReason ?? "Choose a sleep countdown")
                    .onAppear {
                        if returnToTimer {
                            returnToTimer = false
                            setFocus(.timer)
                        }
                    }
                }
                .buttonStyle(PaperButton(.segment))
                .background(enabled ? BenzoTheme.pink : BenzoTheme.subtle,
                            in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(enabled ? BenzoTheme.text : BenzoTheme.border, lineWidth: 1.4)
                        .allowsHitTesting(false)
                }
                .disabled(!enabled)

                if showTimerPicker && enabled {
                    HStack(spacing: 6) {
                        ForEach(SleepCountdown.presets, id: \.self) { minutes in
                            Button("\(minutes) min") {
                                showTimerPicker = false
                                viewModel.scheduleSleep(minutes: minutes)
                            }
                            .buttonStyle(PaperButton(.secondary))
                            .focused($focus, equals: .preset(minutes))
                            .accessibilityFocused($voiceFocus, equals: .preset(minutes))
                            .accessibilityLabel("Sleep in \(minutes) minutes")
                        }
                    }
                    .onAppear {
                        if let first = SleepCountdown.presets.first { setFocus(.preset(first)) }
                    }
                }

                if let reason = viewModel.sleepDisabledReason {
                    Text(reason).foregroundColor(BenzoTheme.textMuted)
                }
            }
            if let message = viewModel.sleepMessage {
                Text(message).foregroundColor(BenzoTheme.textMuted)
            }
        }
        .multilineTextAlignment(.center)
        .onChange(of: enabled) { if !$0 { showTimerPicker = false } }
    }

    private func closePicker() {
        showTimerPicker = false
        setFocus(.timer)
    }

    private func setFocus(_ control: Control) {
        focus = control
        voiceFocus = control
    }

    private func countdown(_ remaining: Int) -> some View {
        let time = String(format: "%d:%02d", remaining / 60, remaining % 60)
        let spokenTime = Duration.seconds(remaining).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
        let compact = onCancel != nil && viewModel.lastSleep != nil
        let layout = compact ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
        return NightShiftCover {
            layout {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("SLEEP REQUEST IN").font(BenzoTheme.caption)
                        Text(time)
                            .font(.system(size: compact ? 26 : 39, weight: .bold))
                            .monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sleep request in \(spokenTime)")
                    if !compact {
                        Spacer(minLength: 0)
                        SleepIllustration(width: 88)
                    }
                }
                Button("Cancel timer") {
                    returnToTimer = onCancel == nil
                    viewModel.cancelScheduledSleep()
                    onCancel?()
                }
                .buttonStyle(PaperButton(.secondary))
                .focused($focus, equals: .cancel)
                .accessibilityFocused($voiceFocus, equals: .cancel)
                .onAppear { setFocus(.cancel) }
            }
        }
    }
}
