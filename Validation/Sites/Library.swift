import AppKit

final class LocalLibrary {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 610),
                                  styleMask: [.titled, .closable, .resizable, .miniaturizable],
                                  backing: .buffered, defer: false)
    private let scroll = NSTextView.scrollableTextView()

    init() {
        window.isReleasedWhenClosed = false
        window.center()
        window.contentView = scroll
        window.minSize = NSSize(width: 460, height: 320)
        guard let text = scroll.documentView as? NSTextView else { return }
        text.isEditable = false
        text.isSelectable = true
        text.isRichText = false
        text.textContainerInset = NSSize(width: 24, height: 20)
        text.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        text.allowsUndo = false
        text.setAccessibilityLabel("本地问答正文")
    }

    func show(offline: Bool) {
        let title = offline ? "AmberKeeper · 离线回读" : "AmberKeeper · 本地记录"
        let text = scroll.documentView as! NSTextView
        do {
            let url = try RecordStore.location
            let hasDirectory = FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path)
            let turns = hasDirectory ? try RecordStore(url: url).list() : []
            window.title = "\(title) · \(turns.count) 轮"
            text.string = turns.isEmpty ? "还没有本地记录。" : turns.map { turn in
                let state = switch turn.state {
                case "complete": "已完成"
                case "partial": "部分回答"
                default: "仅保存提问"
                }
                return "\(turn.site)  ·  \(state)\n\n我的提问\n\(turn.prompt)\n\n回答\n\(turn.answer ?? "—")"
            }.joined(separator: "\n\n────────────────────────────────────\n\n")
        } catch {
            window.title = title
            text.string = "无法读取本地记录。请检查资料库是否存在且仅当前用户可读写。"
        }
        text.scrollToBeginningOfDocument(nil)
        window.makeKeyAndOrderFront(nil)
    }
}
