import SwiftUI

extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255, opacity: 1)
    }
}

struct Palette: Sendable {
    let dark: Bool
    let strong: Bool

    private func color(_ light: UInt32, _ night: UInt32) -> Color { Color(rgb: dark ? night : light) }

    var paper: Color { strong ? color(0xffffff, 0x0c0d0e) : color(0xfffefa, 0x202121) }
    var sidebar: Color { color(0xf4f3ef, 0x191a1b) }
    var text: Color { strong ? color(0x101110, 0xffffff) : color(0x252723, 0xf1f0eb) }
    var secondary: Color { strong ? text : color(0x636059, 0xbdbbb3) }
    var accent: Color { strong ? color(0x703400, 0xffda95) : color(0x8a4809, 0xffc078) }
    var marker: Color { color(0xb36310, 0xefad55) }
    var selected: Color { color(0xf8e5c7, 0x473420) }
    var line: Color { strong ? secondary : color(0xe4e1d9, 0x393b3a) }
    var hover: Color { color(0xeae8e1, 0x2e3031) }
    var error: Color { color(0x9f312d, 0xffa79e) }
    var action: Color { color(0x894304, 0xffc47d) }
    var onAction: Color { color(0xffffff, 0x241609) }
}

extension EnvironmentValues {
    @Entry var ink = Palette(dark: false, strong: false)
}

struct ActionStyle: ButtonStyle {
    @Environment(\.ink) private var ink
    @Environment(\.isEnabled) private var enabled
    var primary = false
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 11).frame(minHeight: 31)
            .foregroundStyle(primary ? ink.onAction : selected ? ink.accent : ink.text)
            .background(primary ? ink.action : selected ? ink.selected : ink.paper, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(primary ? .clear : ink.line))
            .opacity(!enabled ? 0.48 : configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

struct GlyphButton: View {
    @Environment(\.ink) private var ink
    let symbol: String
    let title: String
    var active = false
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .frame(width: 31, height: 31)
                .foregroundStyle(active ? ink.accent : ink.secondary)
                .background(hovering ? ink.hover : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .help(title)
    }
}

struct SiteLabel: View {
    let name: String
    var size: CGFloat = 13
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).imageScale(.medium)
            Text(name)
        }
        .font(.system(size: size, weight: .medium))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch name {
        case "ChatGPT": "bubble.left"
        case "Claude": "sun.max"
        case "DeepSeek": "water.waves"
        default: "text.bubble"
        }
    }
}

struct QuietState: View {
    @Environment(\.ink) private var ink
    let icon: String
    let heading: String
    let detail: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 30, weight: .light)).foregroundStyle(ink.accent)
            Text(heading).font(.system(size: 19, weight: .semibold))
            Text(detail).foregroundStyle(ink.secondary).font(.system(size: 14))
                .lineSpacing(5).multilineTextAlignment(.center).frame(maxWidth: 360)
        }
        .padding(24)
    }
}

struct AmberMark: View {
    static let image = Bundle.main.url(forResource: "logo", withExtension: "png").flatMap(NSImage.init(contentsOf:))

    var body: some View {
        Group {
            if let icon = Self.image { Image(nsImage: icon).resizable().scaledToFit() }
            else { Image(systemName: "bookmark.fill") }
        }.accessibilityHidden(true)
    }
}

/// Highlight the actual local match without reinterpreting the source as Markdown.
struct SearchText: View {
    let text: String
    let query: String
    @Environment(\.ink) private var ink

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty,
           let index = text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) {
            Text(highlight(index))
        } else {
            Text(verbatim: text)
        }
    }

    private func highlight(_ range: Range<String.Index>) -> AttributedString {
        var marked = AttributedString(text[range])
        marked.backgroundColor = ink.selected
        marked.foregroundColor = ink.accent
        return AttributedString(text[..<range.lowerBound]) + marked + AttributedString(text[range.upperBound...])
    }
}
