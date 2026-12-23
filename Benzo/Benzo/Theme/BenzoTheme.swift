import SwiftUI
import AppKit

enum BenzoTheme {
    static let width: CGFloat = 350
    static let inset: CGFloat = 19
    static let surface = ink(0xfffaf0, 0x231e22)
    static let text = ink(0x211921, 0xfffaf0)
    static let textMuted = ink(0x594e52, 0xd1c1c8)
    static let border = text.opacity(0.27)
    static let controlBorder = ink(0x85787d, 0xa6949b)
    static let cover = ink(0xf3acc5, 0xe7a5bd)
    static let subtle = text.opacity(0.055)
    static let pink = ink(0xffbdd7, 0xffbdd7)
    static let onPink = ink(0x211921, 0x211921)
    static let accent = ink(0xe5709a, 0xe5709a)
    static let accentControl = ink(0xa23963, 0xffacce)
    static let errorText = ink(0x9d291f, 0xffaea5)
    static let focus = ink(0x265baa, 0xa4ceff)
    static let title = Font.title.bold()
    static let caption = Font.system(.callout, design: .monospaced).weight(.semibold)
    static let heading = Font.system(size: 14, weight: .semibold)
    static let body = Font.body
    static let small = Font.callout
    static let mono = Font.system(.callout, design: .monospaced)

    /// The outline follows the menu bar. A filled capsule indicates verified
    /// settings even when the pink is indistinguishable from the background.
    static func statusIcon(active: Bool, warning: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 32, height: 22), flipped: false) { _ in
            let rect = NSRect(x: warning ? 2 : 6, y: 5, width: 20, height: 12)
            let capsule = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
            if active {
                NSColor(BenzoTheme.cover).setFill()
                capsule.fill()
            }
            (active ? NSColor(BenzoTheme.onPink) : NSColor.black).setStroke()
            capsule.lineWidth = 1.4
            capsule.stroke()

            let score = NSBezierPath()
            score.move(to: NSPoint(x: rect.minX + 3, y: rect.midY))
            score.line(to: NSPoint(x: rect.maxX - 3, y: rect.midY))
            score.lineWidth = 1.1
            score.stroke()
            if warning {
                // A separate exclamation mark stays clear of the capsule at 1x.
                NSColor.black.setFill()
                NSBezierPath(roundedRect: NSRect(x: 26, y: 9, width: 2.5, height: 9),
                             xRadius: 1.25, yRadius: 1.25).fill()
                NSBezierPath(ovalIn: NSRect(x: 25.75, y: 4, width: 3, height: 3)).fill()
            }
            return true
        }
        image.isTemplate = warning || !active
        return image
    }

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
    var width: CGFloat = 96

    var body: some View {
        if let mascot = NSImage(named: "NightShift") {
            Image(nsImage: mascot)
                .renderingMode(.template)
                .resizable().scaledToFit()
                .foregroundColor(BenzoTheme.onPink)
                .frame(width: width, height: width * 0.75)
                .accessibilityHidden(true)
        }
    }
}

/// A single printed area for the welcome, reported interval and countdown.
/// Ink stays dark on the pink paper in both appearances, including the artwork.
struct NightShiftCover<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundColor(BenzoTheme.onPink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BenzoTheme.cover, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(BenzoTheme.text, lineWidth: 1))
    }
}

struct NightShiftSymbol: View {
    let name: String

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(BenzoTheme.onPink)
            .frame(width: 34, height: 34)
            .background(BenzoTheme.cover, in: Circle())
            .overlay(Circle().strokeBorder(BenzoTheme.text, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

struct PaperButton: ButtonStyle {
    enum Kind { case primary, secondary, link, icon, segment }
    let kind: Kind
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ kind: Kind = .primary) { self.kind = kind }

    func makeBody(configuration: Configuration) -> some View {
        let filled = kind == .primary || kind == .secondary
        let pink = (kind == .primary || kind == .segment) && enabled
        let fill = pink ? BenzoTheme.pink : (kind == .secondary && enabled ? BenzoTheme.surface : BenzoTheme.subtle)
        let outline = pink ? BenzoTheme.text : (enabled ? BenzoTheme.controlBorder : BenzoTheme.border)
        let pressed = configuration.isPressed && enabled
        let shape = RoundedRectangle(cornerRadius: kind == .icon ? 16 : 6)
        configuration.label
            .font(BenzoTheme.heading)
            .foregroundColor(enabled ? (pink ? BenzoTheme.onPink : BenzoTheme.text) : BenzoTheme.textMuted)
            .underline(kind == .link)
            .padding(.horizontal, filled ? 6 : 0)
            .frame(maxWidth: filled || kind == .segment ? .infinity : nil)
            .frame(minWidth: 30, minHeight: filled || kind == .segment ? 40 : 30)
            .background {
                if kind != .link && kind != .segment {
                    shape.fill(fill)
                    if filled {
                        shape.strokeBorder(outline, lineWidth: pink ? 1.4 : 1)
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
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label)
                Spacer(minLength: 0)
                Text(value).fontWeight(.semibold)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                Text(value).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

struct PaperRule: View {
    var strong = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle().fill(strong ? BenzoTheme.text : contrast == .increased ? BenzoTheme.controlBorder : BenzoTheme.border).frame(height: 1)
            .accessibilityHidden(true)
    }
}
