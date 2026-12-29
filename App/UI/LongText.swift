import SwiftUI

/// A long answer remains one selectable string. TextKit can locate a match in
/// a single unbroken line without adding artificial paragraphs to the text.
struct LongText: NSViewRepresentable {
    let text: String
    let query: String
    let reference: Bool
    let locate: Bool
    @Environment(\.ink) private var ink

    final class Passage: NSTextView {
        var theme: Palette?
        var query = ""
        var reference = false
        var locate = false
        var match: NSRange?
        var request: UUID?

        func reveal() {
            guard locate, let match, window != nil else { return }
            let id = UUID()
            request = id
            Task { @MainActor [weak self] in
                await Task.yield()
                guard let self, self.request == id, self.locate, self.window != nil,
                      let layout = self.layoutManager, let container = self.textContainer else { return }
                let glyphs = layout.glyphRange(forCharacterRange: match, actualCharacterRange: nil)
                let rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
                // Keep a few lines of context above and below the first match.
                if rect.minY > 130 { self.scrollToVisible(rect.insetBy(dx: 0, dy: -90)) }
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { request = nil } else { reveal() }
        }
    }

    func makeNSView(context: Context) -> Passage {
        let view = Passage(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.isRichText = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateNSView(_ view: Passage, context: Context) {
        let requested = view.query != query || view.locate != locate
        let changed = !view.string.utf8.elementsEqual(text.utf8) || view.query != query ||
            view.reference != reference || view.theme?.strong != ink.strong || view.theme?.dark != ink.dark
        if changed {
            view.query = query
            view.reference = reference
            view.theme = ink
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = reference ? 5 : 6
            let size: CGFloat = reference ? 14 : 15
            let font = text.hasPrefix("def ") ? NSFont.monospacedSystemFont(ofSize: size, weight: .regular) : NSFont.systemFont(ofSize: size)
            let content = NSMutableAttributedString(string: text, attributes: [
                .foregroundColor: NSColor(ink.text), .font: font, .paragraphStyle: paragraph
            ])
            view.match = nil
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if !term.isEmpty {
                var start = text.startIndex
                for _ in 0..<128 {
                    guard let range = text.range(of: term, options: History.searchOptions, range: start..<text.endIndex),
                          !range.isEmpty else { break }
                    let ns = NSRange(range, in: text)
                    if view.match == nil { view.match = ns }
                    content.addAttributes([.foregroundColor: NSColor(ink.highlightedText),
                                           .backgroundColor: NSColor(ink.highlight)], range: ns)
                    start = range.upperBound
                }
            }
            view.textStorage?.setAttributedString(content)
        }
        if requested {
            view.locate = locate
            view.request = nil
            view.reveal()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Passage, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 1,
              let container = nsView.textContainer, let layout = nsView.layoutManager else { return nil }
        if container.containerSize.width != width {
            container.containerSize = CGSize(width: width, height: .greatestFiniteMagnitude)
        }
        layout.ensureLayout(for: container)
        return CGSize(width: width, height: ceil(layout.usedRect(for: container).height) + 1)
    }
}
