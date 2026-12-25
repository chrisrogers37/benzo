import SwiftUI

struct SleepAssertionsPanel: View {
    @ObservedObject var model: SleepAssertionsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                NightShiftSymbol(name: "waveform.path.ecg")
                Text("Awake now").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if let observation = model.observation {
                    Text(observation.updatedAt.formatted(date: .omitted, time: .standard))
                        .font(BenzoTheme.small).monospacedDigit().foregroundColor(BenzoTheme.textMuted)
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
                Text(model.failureMessage + (model.observation == nil ? "" : " Showing stale data from the last successful check."))
                    .foregroundColor(BenzoTheme.errorText)
            }
            if let observation = model.observation {
                Text(model.error == nil ? "Requests to delay sleep" : "Previous requests to delay sleep")
                    .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                ReportLine("Automatic idle sleep", summary(observation.value, .idleSleep))
                ReportLine("System sleep", summary(observation.value, .systemSleep))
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
        let owners = value.activeProcesses(in: [category])
        guard let first = owners.first else { return "None reported" }
        return owners.count == 1 ? first.displayName : "\(owners.count) processes"
    }

    @ViewBuilder
    private func processGroup(_ value: SleepAssertions, categories: Set<SleepAssertionCategory>, title: String,
                              empty: String?, explanation: String? = nil) -> some View {
        let processes = value.activeProcesses(in: categories)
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
                            Text("PID \(process.pid)").fixedSize().font(BenzoTheme.mono).foregroundColor(BenzoTheme.textMuted)
                        }
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(process.processName).font(BenzoTheme.mono)
                                ForEach(assertions) { assertion in
                                    if !assertion.name.isEmpty { Text(assertion.name) }
                                    Text("\(assertion.type) · \(assertion.id)").font(BenzoTheme.mono)
                                    ForEach(Array(assertion.details.enumerated()), id: \.offset) { _, detail in Text(detail) }
                                }
                            }
                            .foregroundColor(BenzoTheme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled).padding(.vertical, 5)
                        } label: {
                            if let single = assertions.first, assertions.count == 1,
                               !single.name.isEmpty, single.name.count <= 34 {
                                Text(single.name).lineLimit(1).truncationMode(.tail)
                            } else {
                                Text(assertions.count == 1 ? "1 request" : "\(assertions.count) requests")
                            }
                        }
                        .foregroundColor(BenzoTheme.textMuted)
                        .tint(BenzoTheme.accentControl)
                        .accessibilityHint("Review details for \(process.displayName), process ID \(process.pid).")
                    }
                }
            }
            .padding(.top, 2)
        }
    }
}
