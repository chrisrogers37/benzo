import SwiftUI

struct PowerSettingsView<Access: View>: View {
    @ObservedObject var viewModel: BenzoViewModel
    @ViewBuilder let access: Access

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if viewModel.needsRecovery {
                RecoveryView(viewModel: viewModel)
            } else {
                MasterToggleView(viewModel: viewModel)
            }
            if !viewModel.hasHelperAccess {
                Text(accessExplanation)
                    .foregroundColor(BenzoTheme.textMuted)
                access
            } else if viewModel.needsSleepAccessUpdate || viewModel.needsRecovery {
                if viewModel.needsSleepAccessUpdate && viewModel.controlState == .off {
                    Text("Update power access before applying settings to enable Sleep now and its timer.")
                }
                access
            }
            if viewModel.isActive {
                // Keep the controls above long, multi-profile reports, even before scheduling.
                SleepNowButton(viewModel: viewModel)
                PaperRule()
                appliedChanges
            } else if viewModel.controlState == .off {
                PaperRule()
                choices
            }
            if viewModel.canRestore || viewModel.isActive {
                Button { Task { await viewModel.revertToDefaults() } } label: {
                    Label("Restore settings", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(PaperButton(.link))
                .help("Restore the original values Benzo saved before applying your changes.")
                .disabled(!viewModel.canRestore)
                .frame(maxWidth: .infinity)
            }
            if !viewModel.isActive, let message = viewModel.sleepMessage {
                Text(message).foregroundColor(BenzoTheme.textMuted)
            }
        }
        .padding(.vertical, 18)
    }

    private var accessExplanation: String {
        if viewModel.hasSession { return BenzoViewModel.helperRecoveryReason }
        switch viewModel.helperReadiness {
        case .notInstalled, .requiresApproval, .needsOwnerAuthorization:
            return "Set up power access with administrator approval before applying your changes."
        default: return viewModel.helperReadiness.message
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(SleepSetting.allCases) { setting in
                SettingRowView(setting: setting,
                               isEnabled: viewModel.isSelected(setting),
                               isEditBlocked: viewModel.isSelectionEditBlocked,
                               unavailableReason: viewModel.unavailableSettings[setting],
                               onToggle: { viewModel.toggleSetting(setting) })
            }
            Text("Benzo saves the originals before applying changes. Changes affect everyone on this Mac.")
                .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                .padding(.vertical, 14)
            Button("Apply selected settings") { Task { await viewModel.toggleMaster() } }
                .buttonStyle(PaperButton())
                .disabled(!viewModel.canToggleMaster)
        }
    }

    private var appliedChanges: some View {
        let settings = viewModel.settingsSessionSummary.settings
        let frozen = viewModel.frozenSettings ?? []
        let changed = Set(settings.map { $0.cell.key.rawValue })
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(PowerProfile.allCases, id: \.self) { profile in
                let entries = settings.filter { $0.cell.profile == profile }
                if !entries.isEmpty {
                    Text("Changes on \(profile.name)")
                        .textCase(.uppercase)
                        .font(BenzoTheme.caption)
                        .foregroundColor(BenzoTheme.textMuted)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(entries) { item in
                        let before = item.cell.formatted(item.original)
                        let after = item.cell.formatted(item.recorded)
                        ReportLine(item.cell.displayName, "\(before) → \(after)")
                            .accessibilityLabel("\(item.cell.displayName), from \(before) to \(after)")
                        if item.id != entries.last?.id { PaperRule() }
                    }
                }
            }
            if frozen.contains(where: { !Set($0.pmsetKeys).isSubset(of: changed) }) {
                DisclosureGroup("Selected settings") {
                    ForEach(frozen) { setting in
                        Text(setting.label).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct MasterToggleView: View {
    @ObservedObject var viewModel: BenzoViewModel

    private var subtitle: String {
        if viewModel.isActive {
            let profiles = Set(viewModel.settingsSessionSummary.settings.map { $0.cell.profile })
            if profiles.count == 1, let profile = profiles.first { return "Verified on \(profile.name)" }
            return "Selected settings verified"
        }
        if viewModel.controlState == .off {
            if viewModel.selectionAlreadyMatched { return "Your choices already matched. Nothing changed." }
            return viewModel.activeCount == 0 ? "Select a supported change below" : "Choose settings to apply"
        }
        return viewModel.controlState.message
    }

    var body: some View {
        HStack(spacing: 10) {
            NightShiftSymbol(name: viewModel.isActive ? "checkmark" : "slider.horizontal.3")
            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.isActive ? "Settings applied" : viewModel.controlState == .off ? "Settings off" : viewModel.controlState.title)
                    .font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
            }
            Spacer(minLength: 8)
            if viewModel.controlState.isBusy {
                ProgressView().controlSize(.small).accessibilityHidden(true)
            } else {
                Toggle(viewModel.isActive ? "Restore captured settings" : "Apply selected settings",
                       isOn: Binding(get: { viewModel.isActive }, set: { _ in
                           Task { await viewModel.toggleMaster() }
                       }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel("Power settings")
                    .accessibilityHint(viewModel.isActive ? "Restore the saved original values." : "Apply the selected settings.")
                    .tint(BenzoTheme.accentControl)
                    .disabled(!viewModel.canToggleMaster)
            }
        }
        .padding(.vertical, 2)
    }
}

extension PowerProfile {
    var name: String {
        switch self {
        case .ac: return "AC power"
        case .battery: return "battery power"
        case .ups: return "UPS power"
        }
    }
}

extension ManagedCell {
    var displayName: String { ObservedSetting(key: key.rawValue, actualValue: nil).displayName }

    func formatted(_ value: Int?, raw: Bool = false) -> String {
        guard let value else { return "Not recorded" }
        let name = ObservedSetting(key: key.rawValue, actualValue: String(value)).displayValue
        return raw ? "\(name) · \(value)" : name
    }
}

private struct RecoveryView: View {
    @ObservedObject var viewModel: BenzoViewModel
    @State private var deferred: Set<ManagedCell> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !viewModel.conflictsAreCurrent {
                Text(viewModel.controlState.message).lineSpacing(3)
            }
            if let captured = viewModel.capturedAt {
                Text("Captured \(captured.formatted(date: .abbreviated, time: .shortened))")
                    .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
            }
            if !viewModel.conflictsAreCurrent {
                checkAgain
            }
            ForEach(viewModel.conflicts) { conflict in
                if viewModel.conflictsAreCurrent && deferred.contains(conflict.cell) {
                    Text("\(conflict.cell.displayName) · \(conflict.cell.profile.name)")
                        .font(BenzoTheme.heading)
                    Text("Decision deferred. Benzo keeps the recovery record.")
                    Button("Review change") { deferred.remove(conflict.cell) }
                        .buttonStyle(PaperButton(.secondary))
                } else {
                    conflictDetails(conflict)
                }
            }
        }
    }

    private var checkAgain: some View {
        Button {
            deferred.removeAll()
            Task { await viewModel.reconcile() }
        } label: {
            Label("Check again", systemImage: "arrow.clockwise")
        }
        .buttonStyle(PaperButton(.link))
        .accessibilityHint("Refresh recovery status")
    }

    private func conflictDetails(_ conflict: RecoveryConflict) -> some View {
        let cell = conflict.cell
        let current = viewModel.conflictsAreCurrent
        let unavailable = viewModel.executionUncertain || conflict.current == nil
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                NightShiftSymbol(name: "exclamationmark.triangle")
                VStack(alignment: .leading, spacing: 3) {
                    Text(!current ? "Previous reading" : conflict.current == nil ? "A value is unavailable" : "A setting changed")
                        .font(.title3.bold())
                    Text("\(cell.displayName) · \(cell.profile.name)")
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(spacing: 7) {
                ReportLine("Original", cell.formatted(conflict.original, raw: true))
                PaperRule()
                ReportLine("Last verified by Benzo", cell.formatted(conflict.lastVerified, raw: true))
                PaperRule()
                ReportLine(current ? "Now" : "Last observed", conflict.current == nil ? "Unavailable" : cell.formatted(conflict.current, raw: true))
            }
            .padding(12)
            .background(BenzoTheme.subtle, in: RoundedRectangle(cornerRadius: 9))
            if current {
                Text("Other tools can change this value. Check again before choosing what to keep.")
                    .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                checkAgain
                Button("Keep current value") {
                    Task { await viewModel.resolveConflict(conflict, choice: .keepCurrent) }
                }
                .buttonStyle(PaperButton(.secondary)).disabled(unavailable)
                .accessibilityHint("Stop managing \(cell.displayName) on \(cell.profile.name) and leave its current value in place.")
                RestoreConflictButton(conflict: conflict, viewModel: viewModel)
                    .disabled(!viewModel.hasHelperAccess || unavailable)
                Button("Decide later") { _ = deferred.insert(cell) }
                    .buttonStyle(PaperButton(.link)).frame(maxWidth: .infinity)
            }
        }
    }
}

private struct RestoreConflictButton: View {
    let conflict: RecoveryConflict
    @ObservedObject var viewModel: BenzoViewModel
    @State private var confirming = false

    var body: some View {
        let cell = conflict.cell
        Button("Restore original…") { confirming = true }
            .buttonStyle(PaperButton(.secondary))
            .accessibilityHint("Review restoring \(cell.displayName) on \(cell.profile.name).")
            .confirmationDialog("Restore \(cell.displayName)?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Restore original", role: .destructive) {
                    Task { await viewModel.resolveConflict(conflict, choice: .restoreOriginal) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Benzo will replace the current value on \(cell.profile.name) with \(cell.formatted(conflict.original, raw: true)).")
            }
    }
}
