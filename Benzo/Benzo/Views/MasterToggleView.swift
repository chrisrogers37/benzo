import SwiftUI

/// The settings session switch stays in the header through review and recovery.
/// Power access has its own account status. Unknown has no left/right thumb.
struct MasterToggleView: View {
    @ObservedObject var viewModel: BenzoViewModel

    var body: some View {
        HStack(spacing: 6) {
            if let on = viewModel.powerSwitchPosition {
                Text(on ? "On" : "Off").accessibilityHidden(true)
                Toggle("Benzo power", isOn: Binding(
                    get: { on },
                    set: { requested in Task { await viewModel.requestPower(requested) } }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(!viewModel.canUsePowerSwitch)
                .accessibilityLabel("Benzo power")
                .accessibilityHint(on ? "Restore the settings Benzo changed." : "Review proposed changes before turning on.")
                .help(on ? "Turn off and restore Benzo’s changes" : "Preview changes to turn on Benzo")
            } else {
                let busy = viewModel.controlState.isBusy
                Text(busy ? "Wait" : "Locked").accessibilityHidden(true)
                ZStack {
                    Capsule().fill(BenzoTheme.subtle)
                    Capsule().strokeBorder(BenzoTheme.controlBorder)
                    if busy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "lock.fill")
                    }
                }
                .frame(width: 40, height: 23)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Benzo power")
                .accessibilityValue(busy ? viewModel.controlState.title : "Locked. Power state unknown.")
                .disabled(true)
            }
        }
        .font(BenzoTheme.small.weight(.semibold))
        .fixedSize()
    }
}

struct PowerSettingsView<Access: View>: View {
    @ObservedObject var viewModel: BenzoViewModel
    @ViewBuilder let access: Access

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if viewModel.controlState == .off {
                switch viewModel.panel {
                case .suggestions: choices
                case .preview: preview
                default: current
                }
            } else {
                if viewModel.needsRecovery {
                    RecoveryView(viewModel: viewModel)
                } else {
                    PowerStatusView(viewModel: viewModel)
                }
                if !viewModel.hasHelperAccess {
                    Text(accessExplanation).foregroundColor(BenzoTheme.textMuted)
                }
                if !viewModel.hasHelperAccess || viewModel.needsSleepAccessUpdate || viewModel.needsRecovery {
                    access
                }
            }
            if viewModel.isActive {
                // Keep the controls above long, multi-profile reports, even before scheduling.
                SleepNowButton(viewModel: viewModel)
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
            if viewModel.isActive {
                PaperRule()
                appliedChanges
            } else if let message = viewModel.sleepMessage {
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

    private var current: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                NightShiftSymbol(name: "laptopcomputer")
                Text("Current settings").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { Task { await viewModel.refreshProfiles() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(PaperButton(.icon))
                .accessibilityLabel("Refresh settings")
                .disabled(viewModel.isSelectionEditBlocked)
            }
            if let reading = viewModel.profiles {
                ProfileReadings(reading: reading)
                PaperRule()
                Text("Explore ways to reduce wakeups. You’ll see exactly what would change before you decide.")
                    .lineSpacing(2)
                Button("Explore suggestions") { viewModel.panel = .suggestions }
                    .buttonStyle(PaperButton())
                    .disabled(viewModel.isSelectionEditBlocked)
            } else {
                Text("Settings unavailable. Refresh to read this Mac again.")
            }
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            if viewModel.reviewChanged {
                Text("Your settings changed. Nothing was applied. Check your choices and preview again.")
                    .fontWeight(.medium).padding(.bottom, 12)
            }
            Text("Fewer wakeups").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text("Power Nap and network wake can interrupt sleep. Choose what to include in your preview.")
                .lineSpacing(2).padding(.vertical, 8)
            let options = SleepSetting.allCases
            ForEach(options.filter(\.defaultEnabled) + options.filter { !$0.defaultEnabled }) { setting in
                SettingRowView(setting: setting,
                               isEnabled: viewModel.isSelected(setting),
                               isEditBlocked: viewModel.isSelectionEditBlocked,
                               unavailableReason: viewModel.unavailableSettings[setting],
                               onToggle: { viewModel.toggleSetting(setting) })
            }
            Button("Preview changes") { viewModel.panel = .preview }
                .buttonStyle(PaperButton())
                .disabled(viewModel.proposedReview == nil || viewModel.isSelectionEditBlocked)
                .padding(.top, 14)
        }
    }

    @ViewBuilder private var preview: some View {
        if let review = viewModel.presentedReview {
            let count = review.changes.count
            Text(count == 0 ? "Already matches" : count == 1 ? "1 change" : "\(count) changes")
                .font(.title3.bold()).accessibilityAddTraits(.isHeader)
            if count == 0 {
                Text("Your Mac already matches these choices. Nothing needs to change.")
            }
            ForEach(PowerProfile.allCases, id: \.self) { profile in
                let rows = review.rows.filter { $0.cell.profile == profile }
                if !rows.isEmpty {
                    PaperRule()
                    Text(profile.title).font(BenzoTheme.heading).accessibilityAddTraits(.isHeader)
                    ForEach(rows) { row in
                        let mode = row.cell.key == .hibernatemode
                        let before = row.cell.formatted(row.current, raw: mode)
                        let after = row.cell.formatted(row.target, raw: mode)
                        let same = row.current == row.target
                        ReportLine(row.cell.displayName, same ? "\(before) · unchanged" : "\(before) → \(after)")
                            .accessibilityLabel(same ? "\(row.cell.displayName), \(before), unchanged" :
                                                    "\(row.cell.displayName), from \(before) to \(after)")
                    }
                }
            }
            if count > 0 {
                PaperRule()
                Text("Changes affect everyone on this Mac. Benzo rechecks the values and saves the originals for restore.")
                    .lineSpacing(2)
                if viewModel.hasHelperAccess {
                    Button(count == 1 ? "Apply 1 change" : "Apply \(count) changes") {
                        Task { await viewModel.confirmChanges(review) }
                    }
                    .buttonStyle(PaperButton())
                    .disabled(!viewModel.canToggleMaster)
                } else {
                    Text("Power access needs separate approval. You’ll return here to decide whether to apply.")
                        .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
                    access
                }
            }
        } else {
            Text("These choices are no longer available. Go back to review your settings.")
        }
        Button("Keep my settings") { viewModel.panel = .home }
            .buttonStyle(PaperButton(.secondary))
            .disabled(viewModel.isSelectionEditBlocked)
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

private struct PowerStatusView: View {
    @ObservedObject var viewModel: BenzoViewModel

    private var subtitle: String {
        if viewModel.isActive {
            let profiles = Set(viewModel.settingsSessionSummary.settings.map { $0.cell.profile })
            if profiles.count == 1, let profile = profiles.first { return "Verified on \(profile.name)" }
            return "Selected settings verified"
        }
        return viewModel.controlState.message
    }

    var body: some View {
        HStack(spacing: 10) {
            NightShiftSymbol(name: viewModel.isActive ? "checkmark" : "slider.horizontal.3")
            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.isActive ? "Settings applied" : viewModel.controlState.title)
                    .font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
            }
            Spacer(minLength: 8)
            if viewModel.controlState.isBusy {
                ProgressView().controlSize(.small).accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
    }
}

/// A profile snapshot is independent of saved suggestions and session ownership.
struct ProfileReadings: View {
    let reading: ProfileReading

    var body: some View {
        let profiles = reading.snapshot.profiles
        VStack(alignment: .leading, spacing: 11) {
            Text("Read-only · \(reading.date.formatted(date: .abbreviated, time: .shortened))")
                .font(BenzoTheme.small).foregroundColor(BenzoTheme.textMuted)
            Text(profiles.map(\.title).joined(separator: " and "))
                .font(BenzoTheme.heading).accessibilityAddTraits(.isHeader)
            ForEach(ManagedKey.allCases, id: \.self) { key in
                let rows = profiles.map { setting($0, key) }
                if let first = rows.first {
                    if rows.allSatisfy({ $0.actualValue == first.actualValue }) {
                        ReportLine(first.displayName, first.displayValue)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(first.displayName).fontWeight(.medium).accessibilityAddTraits(.isHeader)
                            ForEach(profiles, id: \.self) { profile in
                                ReportLine(profile.title, setting(profile, key).displayValue)
                                    .accessibilityLabel("\(first.displayName), \(profile.title), \(setting(profile, key).displayValue)")
                                    .padding(.leading, 14)
                            }
                        }
                    }
                }
            }
            DisclosureGroup("What these settings do") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hibernation controls how your Mac saves memory during sleep. Standby and automatic power-off can move it into deeper sleep later.")
                    Text("Power Nap allows background updates. TCP keep-alive maintains network connections, which can help Find My.")
                    Text("Proximity wake lets nearby devices wake your Mac. Network wake helps other devices reach shared services.")
                }
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            DisclosureGroup("Technical details") {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(profiles, id: \.self) { profile in
                        Text(profile.title).font(BenzoTheme.heading).padding(.top, 6)
                        ForEach(ManagedKey.allCases, id: \.self) { key in
                            let row = setting(profile, key)
                            Text(row.actualValue == nil ? "\(row.key) · Not reported" : row.rawDetail)
                        }
                    }
                }
                .font(BenzoTheme.mono).foregroundColor(BenzoTheme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
        }
        .font(BenzoTheme.small)
    }

    private func setting(_ profile: PowerProfile, _ key: ManagedKey) -> ObservedSetting {
        let value = reading.snapshot.value(for: ManagedCell(profile: profile, key: key))
        return ObservedSetting(key: key.rawValue, actualValue: value.map(String.init))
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
