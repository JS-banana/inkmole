import SwiftUI

struct ReaderView: View {
    @Bindable var model: Workbench
    let thread: Conversation
    let focus: String
    @Environment(\.ink) private var ink
    @State private var unfolded: Set<String> = []
    @State private var jump: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(ink.line).frame(height: 1)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(thread.turns.enumerated()), id: \.element.id) { index, turn in
                            TurnView(model: model, turn: turn, index: index,
                                     highlighted: focus == turn.id && (!model.query.isEmpty || model.savedOnly || model.returnedTurn == turn.id),
                                     collapsed: !unfolded.contains(turn.id),
                                     reveal: {
                                         if unfolded.remove(turn.id) == nil { unfolded.insert(turn.id) }
                                         else { scroll.scrollTo(turn.id, anchor: .top) }
                                     })
                                .id(turn.id)
                            if index + 1 < thread.turns.count {
                                Rectangle().fill(ink.line).frame(height: 1)
                            }
                        }
                    }
                    .frame(maxWidth: 700, alignment: .leading)
                    .padding(.horizontal, 36).padding(.bottom, 48)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: jump) { _, target in
                    if let target { scroll.scrollTo(target, anchor: .top); jump = nil }
                }
                .onChange(of: focus, initial: true) { _, id in
                    if !model.query.isEmpty || model.savedOnly || model.returnedTurn == id { unfolded.insert(id) }
                    scroll.scrollTo(id, anchor: .top)
                }
                .onChange(of: model.query) { _, value in
                    guard !value.isEmpty else { return }
                    unfolded.insert(focus)
                    scroll.scrollTo(focus, anchor: .top)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            SiteLabel(name: thread.id.site, size: 14)
            Text("·  \(thread.turns.count) 轮").font(.system(size: 13)).foregroundStyle(ink.secondary)
                .monospacedDigit()
            Spacer(minLength: 4)
            if thread.turns.count > 1 {
                Menu {
                    ForEach(Array(thread.turns.enumerated()), id: \.element.id) { offset, turn in
                        Button("\(offset + 1)   \(String(turn.title.prefix(32)))") { jump = turn.id }
                    }
                } label: {
                    Label("跳至提问", systemImage: "list.bullet")
                }
                .menuStyle(.borderlessButton).fixedSize().help("按提问跳转到对应轮次")
            }
            if !model.comparison.ids.isEmpty {
                Button { model.page = .compare } label: {
                    Label("对比 \(model.comparison.ids.count)", systemImage: "rectangle.split.2x1")
                }.buttonStyle(ActionStyle(selected: true))
            }
            if model.mode == .normal {
                Button { model.open(thread.id) } label: { Label("回到官网", systemImage: "arrow.up.right") }
                    .buttonStyle(ActionStyle())
            }
        }
        .frame(height: 63).padding(.horizontal, 24)
    }
}

private struct TurnView: View {
    @Bindable var model: Workbench
    let turn: LocalTurn
    let index: Int
    let highlighted: Bool
    let collapsed: Bool
    let reveal: () -> Void
    @Environment(\.ink) private var ink
    @State private var copied = false
    private var selected: Bool { model.comparison.ids.contains(turn.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Text(String(format: "%02d", index + 1))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(ink.accent)
                Text("我的提问").foregroundStyle(ink.secondary)
                if highlighted {
                    Label("已定位", systemImage: "scope").foregroundStyle(ink.accent)
                }
                Spacer()
                GlyphButton(symbol: copied ? "checkmark" : "doc.on.doc",
                            title: copied ? "已复制提问" : "复制提问") {
                    let clipboard = NSPasteboard.general
                    clipboard.clearContents()
                    copied = clipboard.setString(turn.prompt, forType: .string)
                }
                .task(id: copied) {
                    guard copied else { return }
                    try? await Task.sleep(for: .milliseconds(1400))
                    copied = false
                }
            }
            .font(.system(size: 12, weight: .medium))

            SearchText(text: turn.prompt, query: model.scope == .answer ? "" : model.query).font(.system(size: turn.prompt.count > 125 ? 17 : 20, weight: .semibold))
                .lineSpacing(6).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                .padding(.top, 7)

            if let answer = turn.answer {
                HStack(spacing: 8) {
                    SiteLabel(name: turn.site)
                    if turn.state == "partial" {
                        Label("部分回答", systemImage: "circle.lefthalf.filled")
                            .foregroundStyle(ink.accent).font(.system(size: 12))
                    }
                    Spacer(minLength: 4)
                    if turn.state == "complete" {
                        GlyphButton(symbol: "bookmark", title: "标为精选") { model.keep(turn) }
                    } else if turn.state == "kept" {
                        Button { model.unmark(turn) } label: {
                            Label("已精选", systemImage: "bookmark.fill").foregroundStyle(ink.accent)
                                .font(.system(size: 12, weight: .medium)).frame(minHeight: 30)
                        }.buttonStyle(.plain).help("取消精选，仍保留本地回答")
                            .accessibilityLabel("取消精选，仍保留本地回答")
                    }
                    GlyphButton(symbol: selected ? "checkmark.square.fill" : "rectangle.split.2x1",
                                title: selected ? "移出对比" : "加入对比", active: selected) {
                        model.comparison.toggle(turn)
                    }.disabled(!selected && model.comparison.ids.count >= 3)
                }
                .foregroundStyle(ink.secondary).padding(.top, 21)
                let long = answer.count > 550 || answer.split(separator: "\n").count > 10
                SearchText(text: answer, query: model.scope == .prompt ? "" : model.query)
                    .font(.system(size: 15, design: answer.hasPrefix("def ") ? .monospaced : .default))
                    .lineSpacing(7)
                    .lineLimit(long && collapsed ? 5 : nil)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    .padding(.top, 7)
                if long {
                    Button(collapsed ? "展开回答" : "收起回答", action: reveal).buttonStyle(.link)
                        .foregroundStyle(ink.accent)
                        .frame(minHeight: 28).padding(.top, 6)
                }
            } else {
                Label(turn.state == "question" ? "这轮只保存了提问" : "没有收到可确认的回答",
                      systemImage: turn.state == "question" ? "text.quote" : "clock")
                    .font(.system(size: 13)).foregroundStyle(ink.secondary).padding(.top, 20)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 27).padding(.bottom, 32)
    }
}
