import SwiftUI

struct SleepAssertionsPanel: View {
    @ObservedObject var model: SleepAssertionsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Awake now").font(BenzoTheme.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                if let observation = model.observation {
                    Text(observation.updatedAt.formatted(date: .omitted, time: .standard))
                        .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                        .accessibilityLabel("Last updated \(observation.updatedAt.formatted(date: .omitted, time: .standard))")
                }
                Button(action: model.refresh) {
                    if model.status == .loading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise").font(BenzoTheme.small)
                    }
                }
                .buttonStyle(PaperButton(.icon))
                .accessibilityLabel(model.status == .loading ? "Refreshing sleep activity" : "Refresh sleep activity")
                .disabled(model.status == .loading || model.pollingPaused)
            }
            if model.status == .loading && model.observation == nil {
                Text("Reading sleep activity…")
            } else if model.status == .idle {
                Text("Not checked")
            }
            if model.error != nil {
                Text(model.failureMessage + (model.observation == nil ? "" : " Last successful observation — stale."))
                    .foregroundColor(BenzoTheme.errorText)
            }
            if let observation = model.observation {
                Text(summary(observation.value, .idleSleep))
                Text(summary(observation.value, .systemSleep))
                    .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                DisclosureGroup("Activity details") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(model.pollingPaused ? "Live refresh paused" : "Updates every 5 seconds while Diagnostics is open.")
                            .foregroundColor(BenzoTheme.textMuted)
                        processGroup(observation.value, categories: [.idleSleep], title: "Automatic idle sleep", empty: "No automatic idle-sleep assertions reported.")
                        processGroup(observation.value, categories: [.systemSleep], title: "System sleep", empty: "No system-sleep assertions reported.")
                        processGroup(observation.value, categories: [.displaySleep, .other], title: "Display & other activity", empty: nil,
                                     explanation: "These reports are not classified as preventing system sleep.")
                        VStack(alignment: .leading, spacing: 4) {
                            Text("System information").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                            Text(observation.value.kernelSummary ?? "No kernel assertions reported")
                                .foregroundColor(BenzoTheme.textMuted)
                            Text("Kernel reports are separate from app sleep-prevention assertions.")
                                .foregroundColor(BenzoTheme.textMuted)
                            if !observation.value.kernelDetails.isEmpty || !observation.value.sleepPreventers.isEmpty {
                                DisclosureGroup("Kernel details") {
                                    VStack(alignment: .leading, spacing: 4) {
                                        ForEach(Array((observation.value.kernelDetails + observation.value.sleepPreventers).enumerated()), id: \.offset) { _, detail in Text(detail) }
                                    }
                                    .foregroundColor(BenzoTheme.textMuted)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                }
                                .tint(BenzoTheme.accentControl)
                            }
                        }
                        Text("Automatic idle-sleep prevention does not guarantee that Sleep Now is blocked.")
                            .foregroundColor(BenzoTheme.textMuted)
                    }
                    .font(BenzoTheme.small).padding(.vertical, 9)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 14)
    }

    private func summary(_ value: SleepAssertions, _ category: SleepAssertionCategory) -> String {
        let names = value.processes.filter { process in
            process.assertions.contains { $0.isActive && $0.category == category }
        }.map(\.displayName)
        let kind = category == .idleSleep ? "automatic idle sleep" : "system sleep"
        let stale = model.error != nil
        guard let first = names.first else {
            return stale ? "No requests to delay \(kind) were reported." : "No requests to delay \(kind) reported."
        }
        if names.count == 1 {
            return "\(first) \(stale ? "was" : "is") asking macOS to delay \(kind)."
        }
        return "\(names.count) processes \(stale ? "were" : "are") asking macOS to delay \(kind)."
    }

    @ViewBuilder
    private func processGroup(_ value: SleepAssertions, categories: [SleepAssertionCategory], title: String,
                              empty: String?, explanation: String? = nil) -> some View {
        let processes = value.processes.filter { $0.assertions.contains { $0.isActive && categories.contains($0.category) } }
        if !processes.isEmpty || empty != nil {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                if let explanation { Text(explanation).foregroundColor(BenzoTheme.textMuted) }
                if processes.isEmpty, let empty { Text(empty).foregroundColor(BenzoTheme.textMuted) }
                ForEach(processes) { process in
                    let assertions = process.assertions.filter { $0.isActive && categories.contains($0.category) }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(process.displayName).fontWeight(.medium)
                            Spacer(minLength: 4)
                            Text("PID \(process.pid)").font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                        }
                        ForEach(assertions) { assertion in
                            Text(assertion.name.isEmpty ? assertion.type : assertion.name)
                                .foregroundColor(BenzoTheme.textMuted)
                        }
                        DisclosureGroup("Assertion details") {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(assertions) { assertion in
                                    Text(process.processName)
                                    Text("\(assertion.type) · \(assertion.id)")
                                    ForEach(Array(assertion.details.enumerated()), id: \.offset) { _, detail in Text(detail) }
                                }
                            }
                            .foregroundColor(BenzoTheme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                        }
                        .tint(BenzoTheme.accentControl)
                    }
                }
            }
            .padding(.top, 2)
        }
    }
}
