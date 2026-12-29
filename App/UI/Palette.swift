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

    var paper: Color { strong ? color(0xffffff, 0x0c0d0e) : color(0xfffefa, 0x1d2026) }
    var sidebar: Color { color(0xf2f4f3, 0x171a1f) }
    var text: Color { strong ? color(0x101110, 0xffffff) : color(0x20272f, 0xe9edf1) }
    var secondary: Color { strong ? text : color(0x56616a, 0xafb8c0) }
    var accent: Color { strong ? color(0x00443a, 0xc3fff0) : color(0x146358, 0x91decb) }
    var marker: Color { strong ? accent : color(0x297667, 0x7cd2ba) }
    var selected: Color { color(0xdcece7, 0x243e3b) }
    var bookmark: Color { strong ? color(0x742700, 0xffd49b) : color(0x923e07, 0xffaf67) }
    var highlight: Color { color(0xffe199, 0x60441c) }
    var highlightedText: Color { color(0x673800, 0xffe1a1) }
    var line: Color { strong ? secondary : color(0xe1e4e2, 0x363b42) }
    var hover: Color { color(0xe5eae9, 0x2b3036) }
    var error: Color { color(0x953e2b, 0xffa79e) }
    var action: Color { color(0x146358, 0x91decb) }
    var onAction: Color { color(0xffffff, 0x0e2824) }

    var chrome: Color { color(0xf8faf9, 0x202628) }
    var switchTrack: Color { color(0xe9eeec, 0x171c1d) }
    var switchFace: Color { color(0xffffff, 0x3c4847) }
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
    @Environment(\.isEnabled) private var enabled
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
                .opacity(enabled ? 1 : 0.45)
                .background(active ? ink.selected : hovering ? ink.hover : .clear, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(ink.strong && active ? ink.accent : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(title)
    }
}

struct ServiceMark: View {
    @Environment(\.ink) private var ink
    let name: String
    var size: CGFloat = 16

    var body: some View {
        Group {
            if let site = Site(rawValue: name), let mark = Brand.marks[site] {
                Image(nsImage: mark)
                    .renderingMode(site == .chatGPT ? .template : .original)
                    .resizable().interpolation(.high).scaledToFit()
                    .foregroundStyle(ink.text)
                    .frame(width: site == .chatGPT ? size * 0.86 : size)
            } else {
                Image(systemName: "text.bubble").foregroundStyle(ink.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(name)
    }
}

struct ServiceSwitcher: View {
    @Environment(\.ink) private var ink
    let current: Site?
    var second: Site?
    let status: (Site) -> String
    let choose: (Site) -> Void

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Site.allCases, id: \.self) { site in
                ServiceButton(site: site, title: site.rawValue + " · " + status(site),
                              active: site == current, paired: site == second && site != current) {
                    choose(site)
                }
            }
        }
        .padding(3)
        .background(ink.switchTrack, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

private struct ServiceButton: View {
    @Environment(\.ink) private var ink
    @State private var hovered = false
    let site: Site
    let title: String
    let active: Bool
    let paired: Bool
    let choose: () -> Void

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let fill: Color = active ? ink.switchFace : (hovered ? ink.hover : .clear)
        let border = StrokeStyle(lineWidth: 1.2, dash: paired ? [2, 2] : [])
        return shape.fill(fill)
            .shadow(color: Color.black.opacity(active && !ink.strong ? 0.1 : 0), radius: 1.4, y: 1)
            .overlay {
                if paired || (active && ink.strong) { shape.strokeBorder(ink.accent, style: border) }
            }
            .overlay(alignment: .bottom) {
                if active { Capsule().fill(ink.accent).frame(width: 12, height: 2).offset(y: 2) }
            }
    }

    var body: some View {
        Button(action: choose) {
            ServiceMark(name: site.rawValue, size: site == .deepSeek ? 23 : 21)
                .frame(width: 36, height: 30)
                .background(face).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(active ? "当前站点" : paired ? "并排站点" : "")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(title + "　⌘" + String((Site.allCases.firstIndex(of: site) ?? 0) + 1))
    }
}

struct SiteLabel: View {
    let name: String
    var size: CGFloat = 13
    var body: some View {
        HStack(spacing: 6) {
            ServiceMark(name: name, size: size + 2).accessibilityHidden(true)
            Text(name)
        }
        .font(.system(size: size, weight: .medium))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

struct CopyControl: View {
    let model: Workbench
    let turn: LocalTurn
    var compact = false
    @Environment(\.ink) private var ink
    @State private var copied: String?

    var body: some View {
        Group {
            if turn.answer != nil {
                HStack(spacing: 0) {
                    Button { copy(.answer) } label: { label("回答") }
                        .buttonStyle(.plain).padding(.horizontal, 5)
                        .accessibilityLabel(copied.map { "已复制" + $0 } ?? "复制回答")
                        .help("复制完整回答")
                    Rectangle().fill(ink.strong ? ink.secondary : ink.line).frame(width: 1, height: 14)
                    Menu {
                        Button("复制提问") { copy(.question) }
                        Button("复制回答") { copy(.answer) }
                    } label: {
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
                            .frame(width: 22, height: 28).contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("复制提问或回答").help("更多复制选项")
                }
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(ink.strong ? ink.secondary : .clear))
            } else {
                Button { copy(.question) } label: { label("提问") }
                    .buttonStyle(.plain)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(copied == nil ? ink.secondary : ink.accent)
        .tint(ink.secondary)
        .task(id: copied) {
            guard copied != nil else { return }
            do { try await Task.sleep(for: .milliseconds(1400)) } catch { return }
            copied = nil
        }
    }

    @ViewBuilder private func label(_ subject: String) -> some View {
        let label = Label(copied.map { "已复制" + $0 } ?? "复制" + subject,
                          systemImage: copied == nil ? "doc.on.doc" : "checkmark")
            .frame(minHeight: 28).contentShape(Rectangle())
        if compact { label.labelStyle(.iconOnly) } else { label }
    }

    private func copy(_ part: Workbench.CopyPart) {
        if model.copy(part, of: turn) { copied = part == .question ? "提问" : "回答" }
    }
}

struct AnswerActions: View {
    let model: Workbench
    let turn: LocalTurn
    var offersComparison = true
    @Environment(\.ink) private var ink

    var body: some View {
        HStack(spacing: 16) {
            CopyControl(model: model, turn: turn, compact: !offersComparison)
            if turn.finished {
                let kept = turn.state == "kept"
                Button {
                    if kept { model.unmark(turn) } else { model.keep(turn) }
                } label: {
                    Label(kept ? "已精选" : "精选", systemImage: kept ? "bookmark.fill" : "bookmark")
                        .frame(minHeight: 30).contentShape(Rectangle())
                }
                .foregroundStyle(kept ? ink.bookmark : ink.secondary)
                .help(kept ? "取消精选，仍保留本地回答" : "标为精选")
                .accessibilityLabel(kept ? "取消精选，仍保留本地回答" : "标为精选")
            }
            if offersComparison {
                let chosen = model.comparison.ids.contains(turn.reference)
                let full = !chosen && model.comparison.ids.count >= 3
                Button { model.toggleComparison(turn) } label: {
                    Label(chosen ? "已加入" : "加入对比",
                          systemImage: chosen ? "checkmark.square.fill" : "rectangle.split.2x1")
                        .frame(minHeight: 30).contentShape(Rectangle())
                }
                .foregroundStyle(chosen ? ink.accent : ink.secondary)
                .disabled(full)
                .help(full ? "已选三条，请先移出一条回答" : chosen ? "移出对比" : "加入对比")
                .accessibilityLabel(chosen ? "移出对比" : "加入对比")
            }
        }
        .font(.system(size: 12, weight: .medium)).buttonStyle(.plain).lineLimit(1).fixedSize(horizontal: true, vertical: false)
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

struct BrandMark: View {
    var body: some View {
        Group {
            if let icon = Brand.icon { Image(nsImage: icon).resizable().interpolation(.high).scaledToFit() }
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
        if term.isEmpty {
            Text(verbatim: text)
        } else {
            Text(marked(term))
        }
    }

    private func marked(_ term: String) -> AttributedString {
        var result = AttributedString()
        var start = text.startIndex
        // Bound layout work for multi-megabyte answers with a very common query.
        for _ in 0..<128 {
            guard let range = text.range(of: term, options: History.searchOptions, range: start..<text.endIndex),
                  !range.isEmpty else { break }
            result += AttributedString(text[start..<range.lowerBound])
            var hit = AttributedString(text[range])
            hit.backgroundColor = ink.highlight
            hit.foregroundColor = ink.highlightedText
            result += hit
            start = range.upperBound
        }
        result += AttributedString(text[start...])
        return result
    }
}

/// Hint at the remaining rows without fading the final line once it is reachable.
struct OverflowEdge: ViewModifier {
    let background: Color
    @Environment(\.ink) private var ink
    @State private var more = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.visibleRect.maxY + 1 < geometry.contentSize.height
            } action: { _, value in more = value }
            .overlay(alignment: .bottom) {
                if more && !ink.strong {
                    LinearGradient(colors: [background.opacity(0), background], startPoint: .top, endPoint: .bottom)
                        .frame(height: 14).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }
}
