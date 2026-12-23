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
        VStack(spacing: 9) {
            if let seconds = viewModel.sleepRemainingSeconds {
                countdown(seconds)
            } else {
                HStack(spacing: 2) {
                    Button(action: viewModel.sleepNow) {
                        Label(viewModel.sleepRequestInFlight ? "Requesting sleep…" : "Sleep now", systemImage: "moon")
                    }
                    .focused($focus, equals: .sleep)
                    .accessibilityFocused($voiceFocus, equals: .sleep)
                    .help(viewModel.sleepDisabledReason ?? "Send a sleep request using the applied settings")
                    Button {
                        showTimerPicker.toggle()
                        if showTimerPicker { setFocus(.preset(5)) }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "clock")
                            Image(systemName: "chevron.down").font(.system(size: 10))
                        }
                    }
                    .frame(width: 60)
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
                .buttonStyle(PaperButton())
                .disabled(!viewModel.canSleep)

                if showTimerPicker && viewModel.canSleep {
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
        .onChange(of: viewModel.canSleep) { if !$0 { showTimerPicker = false } }
        .onExitCommand(perform: showTimerPicker ? { showTimerPicker = false; setFocus(.timer) } : nil)
    }

    private func setFocus(_ control: Control) {
        focus = control
        voiceFocus = control
    }

    private func countdown(_ remaining: Int) -> some View {
        let time = String(format: "%d:%02d", remaining / 60, remaining % 60)
        return VStack(spacing: 8) {
            Image(systemName: "clock").font(.system(size: 20)).accessibilityHidden(true)
            Text("Sleep in \(time)").font(.system(size: 25, weight: .bold)).monospacedDigit()
            Button("Cancel timer") {
                returnToTimer = onCancel == nil
                viewModel.cancelScheduledSleep()
                onCancel?()
            }
                .buttonStyle(PaperButton(.secondary))
                .background(BenzoTheme.surface, in: RoundedRectangle(cornerRadius: 6))
                .accessibilityValue("\(remaining / 60) minutes, \(remaining % 60) seconds remaining")
                .focused($focus, equals: .cancel)
                .accessibilityFocused($voiceFocus, equals: .cancel)
                .onAppear { setFocus(.cancel) }
        }
        .foregroundColor(BenzoTheme.onPink)
        .padding(17)
        .background(BenzoTheme.pink, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(BenzoTheme.text, lineWidth: 1))
    }
}
