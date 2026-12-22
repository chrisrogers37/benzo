import SwiftUI

struct SettingRowView: View {
    let setting: SleepSetting
    let isEnabled: Bool
    let isEditBlocked: Bool
    let unavailableReason: String?
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { isEnabled }, set: { _ in onToggle() })) {
                Text(setting.label)
                    .font(BenzoTheme.heading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .toggleStyle(.checkbox)
            .disabled(isEditBlocked || unavailableReason != nil)
            .accessibilityHint(unavailableReason ?? setting.description)

            Text(unavailableReason ?? setting.description)
                .font(BenzoTheme.small)
                .foregroundColor(BenzoTheme.textMuted)
                .padding(.leading, 22)
                .fixedSize(horizontal: false, vertical: true)
            PaperRule().padding(.top, 5)
        }
        .padding(.top, 8)
    }
}
