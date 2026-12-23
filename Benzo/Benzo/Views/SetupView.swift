import SwiftUI

struct SetupView: View {
    @ObservedObject var viewModel: BenzoViewModel
    let onBack: () -> Void
    @State private var confirmingRemoval = false
    @State private var showingManagement = false

    private var readiness: HelperReadiness { viewModel.helperReadiness }
    private var busy: Bool { viewModel.isRefreshingHelper || viewModel.isPerformingHelperSetup }
    private var initialSetup: Bool {
        readiness == .notInstalled || readiness == .requiresApproval || readiness == .needsOwnerAuthorization
    }

    private var heading: String {
        if initialSetup { return "One approval for this account" }
        if viewModel.needsSleepAccessUpdate { return "Settings access only" }
        return readiness.title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                NightShiftSymbol(name: readiness == .ready ? "checkmark.shield" : "lock")
                Text(heading)
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
            }
            if initialSetup {
                Text("With administrator approval, Benzo installs a limited command to apply and restore power settings and request sleep.")
                Text("Other programs in this account can also run those commands. Changes affect everyone on this Mac.")
                    .fontWeight(.medium)
                Text("You can remove access after restoring your settings.")
                    .foregroundColor(BenzoTheme.textMuted)
            } else {
                Text(readiness.message)
            }
            if viewModel.hasSession && !viewModel.hasHelperAccess {
                Text(BenzoViewModel.helperRecoveryReason).foregroundColor(BenzoTheme.errorText)
            } else if viewModel.needsRecovery {
                Text(viewModel.controlState.message)
            }
            if viewModel.needsSleepAccessUpdate {
                Text("Updating adds Sleep now and the timer. Other programs in this account can also request sleep after administrator approval.")
            }
            if let error = viewModel.helperSetupError {
                Text(error).foregroundColor(BenzoTheme.errorText)
            }
            if busy {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(viewModel.isPerformingHelperSetup ? "Waiting for power access…" : "Checking power access…")
                }.accessibilityElement(children: .combine)
            }
            PaperRule()
            if readiness == .ready {
                DisclosureGroup("Advanced", isExpanded: $showingManagement) {
                    VStack(alignment: .leading, spacing: 12) { actions }.padding(.top, 12)
                }
                .font(BenzoTheme.heading)
            } else {
                actions
            }
            if initialSetup {
                Button("Use diagnostics only") {
                    viewModel.showHelperSetup = false
                    viewModel.showDiagnostics = true
                }
                .buttonStyle(PaperButton(.secondary)).disabled(busy)
            }
            Button { Task { await viewModel.refreshHelperReadiness() } } label: {
                Label("Check again", systemImage: "arrow.clockwise")
            }
            .buttonStyle(PaperButton(.link)).disabled(busy)
            .frame(maxWidth: .infinity)
            if readiness == .ready {
                Button("Done", action: onBack).buttonStyle(PaperButton(showingManagement ? .secondary : .primary))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lineSpacing(2)
        .padding(.vertical, 20)
        .onAppear { if viewModel.needsSleepAccessUpdate { showingManagement = true } }
        .onChange(of: viewModel.needsSleepAccessUpdate) { needed in
            if needed { showingManagement = true }
        }
    }

    @ViewBuilder
    private var actions: some View {
        if readiness.supportsRepair && !viewModel.canReplaceHelper && !busy {
            Text(BenzoViewModel.helperReplacementBlockedReason).font(BenzoTheme.small)
        }

        if initialSetup {
            Button("Set up power access") {
                Task {
                    if readiness == .needsOwnerAuthorization { await viewModel.authorizeCurrentAccount() }
                    else { await viewModel.registerHelper() }
                }
            }
            .buttonStyle(PaperButton()).disabled(!viewModel.canBeginHelperSetup)
        } else if readiness.supportsRepair {
            Button("Repair / update power access") { Task { await viewModel.replaceHelper() } }
                .buttonStyle(PaperButton())
                .disabled(!viewModel.canReplaceHelper || busy)
        }

        if readiness == .ready || readiness == .unavailable(.incompatible) {
            if !viewModel.canRemoveHelper && !busy {
                Text(BenzoViewModel.helperRemovalBlockedReason).font(BenzoTheme.small)
            }
            Button("Remove power access…") { confirmingRemoval = true }
                .buttonStyle(PaperButton(.link))
                .disabled(!viewModel.canRemoveHelper || busy)
                .confirmationDialog("Remove Benzo’s power access?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
                    Button("Remove power access", role: .destructive) { Task { await viewModel.removeHelper() } }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This removes Benzo’s power tool and permission to run it. Setup will be needed to change settings again. Your account and recovery records are retained.")
                }
        }
    }
}
