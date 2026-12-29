import SwiftUI

struct ReaderView: View {
    @Bindable var model: Workbench
    let thread: Conversation
    let focus: TurnReference
    @Environment(\.ink) private var ink
    @State private var unfolded: Set<TurnReference> = []
    @State private var jump: TurnReference?

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(ink.line).frame(height: 1)
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(thread.turns.enumerated()), id: \.element.reference) { index, turn in
                            VStack(spacing: 0) {
                                TurnView(model: model, turn: turn, index: index, single: thread.turns.count == 1,
                                         highlighted: focus == turn.reference &&
                                            (!model.query.isEmpty || model.savedOnly || model.returnedTurn == turn.reference),
                                         collapsed: !unfolded.contains(turn.reference),
                                         reveal: {
                                             if unfolded.remove(turn.reference) == nil { unfolded.insert(turn.reference) }
                                             else { scroll.scrollTo(turn.reference, anchor: .top) }
                                         })
                                if index + 1 < thread.turns.count {
                                    Rectangle().fill(ink.line).frame(height: 1)
                                }
                            }
                            .id(turn.reference)
                        }
                    }
                    .frame(maxWidth: 716, alignment: .leading)
                    .padding(.horizontal, 28).padding(.bottom, 48)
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
        HStack(spacing: 8) {
            GlyphButton(symbol: "sidebar.left", title: model.sidebarHidden ? "显示侧栏" : "收起侧栏") {
                model.sidebarHidden.toggle()
            }
            if !model.query.isEmpty, let position = model.resultPosition {
                HStack(spacing: 1) {
                    Text(model.hits.count == 1 ? "1 条结果" : "结果 \(position) / \(model.hits.count)")
                        .font(.system(size: 12, weight: .medium)).monospacedDigit()
                        .accessibilityLabel("第 \(position) 条，共 \(model.hits.count) 条搜索结果")
                    if model.hits.count > 1 {
                        GlyphButton(symbol: "chevron.up", title: "上一条搜索结果 ⇧⌘G") { model.stepMatch(-1) }
                        GlyphButton(symbol: "chevron.down", title: "下一条搜索结果 ⌘G") { model.stepMatch(1) }
                    }
                }
                .fixedSize().foregroundStyle(ink.secondary)
                Rectangle().fill(ink.line).frame(width: 1, height: 16)
            }
            SiteLabel(name: thread.id.site, size: 14)
            if model.query.isEmpty || model.mode != .normal {
                Text("\(thread.turns.count) 轮对话").font(.system(size: 12)).foregroundStyle(ink.secondary)
                    .monospacedDigit().lineLimit(1)
            }
            Spacer(minLength: 4)
            if thread.turns.count > 1 {
                Menu {
                    ForEach(Array(thread.turns.enumerated()), id: \.element.reference) { offset, turn in
                        Button("\(offset + 1)   \(String(turn.title.prefix(32)))") { jump = turn.reference }
                    }
                } label: {
                    Label("跳至提问", systemImage: "list.bullet")
                }
                .menuStyle(.borderlessButton).fixedSize().help("按提问跳转到对应轮次")
            }
            if model.sidebarHidden {
                Button { model.page = .compare } label: {
                    Label("对比台", systemImage: "rectangle.split.2x1")
                }.buttonStyle(ActionStyle(selected: !model.comparison.ids.isEmpty))
            }
            if model.mode == .normal {
                Button { model.open(thread.id) } label: { Label("回到官网", systemImage: "arrow.up.right") }
                    .buttonStyle(ActionStyle())
            }
        }
        .frame(height: 55).padding(.horizontal, 20)
    }
}

private struct TurnView: View {
    @Bindable var model: Workbench
    let turn: LocalTurn
    let index: Int
    let single: Bool
    let highlighted: Bool
    let collapsed: Bool
    let reveal: () -> Void
    @Environment(\.ink) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(String(format: "%02d", index + 1))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(highlighted ? ink.highlightedText : ink.accent)
                    .frame(minWidth: 28, minHeight: 24)
                    .background(highlighted ? ink.highlight : .clear, in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityLabel("第 \(index + 1) 轮，我的提问" + (highlighted ? "，已定位" : ""))
                SearchText(text: turn.prompt, query: model.scope == .answer ? "" : model.query)
                    .font(.system(size: turn.prompt.utf8.count > 240 ? 17 : 19, weight: .semibold))
                    .lineSpacing(6).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let answer = turn.answer {
                let long = (!single || answer.utf8.count > 10_000) &&
                    (answer.utf8.count > 1_600 || answer.split(separator: "\n", maxSplits: 12).count > 12)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    ServiceMark(name: turn.site).font(.system(size: 14, weight: .medium)).frame(width: 28)
                    SearchText(text: answer, query: model.scope == .prompt ? "" : model.query)
                        .font(.system(size: 15, design: answer.hasPrefix("def ") ? .monospaced : .default))
                        .lineSpacing(6).lineLimit(long && collapsed ? 7 : nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .accessibilityHint("来自 " + turn.site)
                }
                .padding(.top, 16)
                if long {
                    Button(collapsed ? "展开回答" : "收起回答", action: reveal)
                        .buttonStyle(.link).foregroundStyle(ink.accent)
                        .frame(minHeight: 28).padding(.leading, 38).padding(.top, 6)
                }
                HStack(spacing: 8) {
                    if turn.state == "partial" {
                        Label("部分回答", systemImage: "circle.lefthalf.filled")
                            .foregroundStyle(ink.secondary).font(.system(size: 12))
                    } else if highlighted && model.query.isEmpty && model.returnedTurn == turn.reference {
                        Text("已定位到原文").foregroundStyle(ink.secondary).font(.system(size: 12))
                    }
                    Spacer(minLength: 4)
                    AnswerActions(model: model, turn: turn)
                }
                .padding(.leading, 38).padding(.top, 10)
            } else {
                HStack {
                    Label(turn.state == "question" ? "这轮只保存了提问" : "没有收到可确认的回答",
                          systemImage: turn.state == "question" ? "text.quote" : "clock")
                    Spacer()
                    CopyControl(model: model, turn: turn)
                }.font(.system(size: 13)).foregroundStyle(ink.secondary)
                .padding(.top, 14).padding(.leading, 38)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 24).padding(.bottom, 15)
    }
}
