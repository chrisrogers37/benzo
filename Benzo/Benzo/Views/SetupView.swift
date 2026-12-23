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

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Image(systemName: readiness == .ready ? "checkmark.shield" : "lock")
                .font(.system(size: 24)).accessibilityHidden(true)
            Text(initialSetup ? "One approval for this account" : readiness.title)
                .font(BenzoTheme.title).tracking(-0.7)
                .accessibilityAddTraits(.isHeader)
            if initialSetup {
                Text("Administrator approval installs a limited command to apply and restore settings and request sleep.")
                Text("Other programs in this account can also run those commands. Changes affect everyone on this Mac.")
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
                Text("Update power access to enable Sleep now and its timer.")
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
            Button("Check again") { Task { await viewModel.refreshHelperReadiness() } }
                .buttonStyle(PaperButton(.link)).disabled(busy)
            if readiness == .ready {
                Button("Done", action: onBack).buttonStyle(PaperButton())
            } else if initialSetup {
                Button("Use diagnostics only") {
                    viewModel.showHelperSetup = false
                    viewModel.showDiagnostics = true
                }
                .buttonStyle(PaperButton(.link)).disabled(busy)
            }
        }
        .lineSpacing(3)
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
