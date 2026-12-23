import SwiftUI

/// Keep infrequent actions in the system menu. Results stay visible after it closes.
struct BenzoMenu: View {
    @ObservedObject var viewModel: BenzoViewModel
    @ObservedObject var updates: UpdateViewModel
    let onSetup: () -> Void

    var body: some View {
        Menu {
            Toggle("Launch at login", isOn: $viewModel.launchAtLogin)
                .disabled(viewModel.isPreparingToQuit)
            Button("Manage power access", action: onSetup)
                .disabled(viewModel.sleepRequestInFlight || viewModel.folderIssue != nil)
            Divider()
            Text("Benzo \(updates.version.display)")
            Button(updates.state == .checking ? "Checking…" : "Check for updates…") {
                updates.checkForUpdates()
            }
            .disabled(updates.state == .checking)
            Divider()
            Button("Quit Benzo", action: viewModel.quit)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(BenzoTheme.text)
        .frame(width: 30, height: 30)
        .background(Circle().fill(BenzoTheme.subtle))
        .fixedSize()
        .accessibilityLabel("Benzo menu")
        .help("Power access, launch at login, updates and quit")
    }
}

struct FooterView: View {
    @ObservedObject var updates: UpdateViewModel

    var body: some View {
        if updates.state != .idle {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(updates.message ?? "Checking for updates…")
                        .font(BenzoTheme.heading)
                    Spacer()
                    Button(action: updates.cancelCheck) {
                        Image(systemName: "xmark").font(BenzoTheme.small)
                    }
                    .buttonStyle(PaperButton(.icon))
                    .accessibilityLabel("Dismiss update check")
                }
                if updates.hasUpdate {
                    Text("Compatibility isn't verified here. Review release requirements. Resolve any recovery before replacing Benzo.")
                }
                if updates.pageURL != nil {
                    Button(updates.hasUpdate ? "View release" : "View releases", action: updates.openReleasePage)
                        .buttonStyle(PaperButton(.link))
                }
                if updates.browserOpenFailed {
                    Text("Couldn't open the browser. Visit github.com/chrisrogers37/benzo/releases.")
                        .textSelection(.enabled)
                }
                PaperRule()
            }
            .padding(.vertical, 8)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
