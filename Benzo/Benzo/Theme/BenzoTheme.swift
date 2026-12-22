import SwiftUI
import AppKit

enum BenzoTheme {
    static let width: CGFloat = 350
    static let inset: CGFloat = 19
    static let surface = ink(0xfffaf0, 0x231e22)
    static let text = ink(0x201b1c, 0xfffaf0)
    static let textMuted = ink(0x63585b, 0xd1c1c8)
    static let border = text.opacity(0.24)
    static let subtle = text.opacity(0.055)
    static let pink = ink(0xffbdd7, 0xffbdd7)
    static let onPink = ink(0x201b1c, 0x201b1c)
    static let accent = ink(0xe5709a, 0xe5709a)
    static let accentControl = ink(0xa23963, 0xffacce)
    static let errorText = ink(0x9d291f, 0xffaea5)
    static let focus = ink(0x265baa, 0xa4ceff)
    static let title = Font.system(size: 22, weight: .bold)
    static let heading = Font.system(size: 14, weight: .semibold)
    static let body = Font.system(size: 13)
    static let small = Font.system(size: 12)
    static let mono = Font.system(size: 12, design: .monospaced)

    private static func ink(_ day: Int, _ night: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : day
            return NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

struct BenzoWordmark: View {
    var body: some View {
        HStack(spacing: 7) {
            VStack(spacing: 0) {
                BenzoTheme.surface
                BenzoTheme.text.frame(height: 1)
                BenzoTheme.accent
            }
            .frame(width: 20, height: 13)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(BenzoTheme.text, lineWidth: 1))
            .rotationEffect(.degrees(-20))
            Text("benzo.")
                .font(.system(size: 21, weight: .heavy, design: .rounded))
                .tracking(-1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Benzo")
        .accessibilityAddTraits(.isHeader)
    }
}

struct SleepIllustration: View {
    var body: some View {
        if let mascot = NSImage(named: "NightShift") {
            Image(nsImage: mascot)
                .renderingMode(.template)
                .resizable().scaledToFit()
                .foregroundColor(BenzoTheme.text)
                .frame(width: 96, height: 72)
                .accessibilityHidden(true)
        }
    }
}

struct PaperButton: ButtonStyle {
    enum Kind { case primary, secondary, link, icon }
    let kind: Kind
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ kind: Kind = .primary) { self.kind = kind }

    func makeBody(configuration: Configuration) -> some View {
        let filled = kind == .primary || kind == .secondary
        let pink = kind == .primary && enabled
        let pressed = configuration.isPressed && enabled
        let shape = RoundedRectangle(cornerRadius: kind == .icon ? 16 : 6)
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(enabled ? (pink ? BenzoTheme.onPink : BenzoTheme.text) : BenzoTheme.textMuted)
            .underline(kind == .link)
            .frame(maxWidth: filled ? .infinity : nil)
            .frame(minWidth: 30, minHeight: filled ? 40 : 30)
            .background {
                if kind != .link {
                    shape.fill(pink ? BenzoTheme.pink : BenzoTheme.subtle)
                    if filled {
                        shape.strokeBorder(pink ? BenzoTheme.text : BenzoTheme.border, lineWidth: pink ? 1.4 : 1)
                    }
                }
                if pressed { shape.fill(BenzoTheme.text.opacity(0.14)) }
            }
            .contentShape(Rectangle())
            .overlay {
                if focused { shape.stroke(BenzoTheme.focus, lineWidth: 2).padding(-2) }
            }
            .offset(y: pressed && !reduceMotion ? 1 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: pressed)
    }
}

struct ReportLine: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
            Spacer(minLength: 0)
            Text(value).fontWeight(.semibold).multilineTextAlignment(.trailing)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

struct PaperRule: View {
    var strong = false
    var body: some View {
        Rectangle().fill(strong ? BenzoTheme.text : BenzoTheme.border).frame(height: 1)
            .accessibilityHidden(true)
    }
}
