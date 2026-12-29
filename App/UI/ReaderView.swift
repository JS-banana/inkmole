import SwiftUI

struct ReaderView: View {
    @Bindable var model: Workbench
    let thread: Conversation
    let focus: TurnReference
    var reference = false
    @Environment(\.ink) private var ink
    @State private var unfolded: Set<TurnReference> = []
    @State private var jump: TurnReference?

    var body: some View {
        VStack(spacing: 0) {
            if !reference {
                header
                Rectangle().fill(ink.line).frame(height: 1)
            }
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !reference && model.recap.available { conversationHeading.id(thread.id) }
                        ForEach(Array(thread.turns.enumerated()), id: \.element.reference) { index, turn in
                            VStack(spacing: 0) {
                                TurnView(model: model, turn: turn, index: index, reference: reference, single: thread.turns.count == 1,
                                         highlighted: focus == turn.reference &&
                                            (reference || model.numbered || model.returnedTurn == turn.reference),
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
                    .padding(.horizontal, reference ? 20 : 30).padding(.bottom, 48)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: jump) { _, target in
                    if let target { scroll.scrollTo(target, anchor: .top); jump = nil }
                }
                .onChange(of: focus, initial: true) { _, id in
                    if reference || model.numbered || model.returnedTurn == id {
                        unfolded.insert(id)
                        scroll.scrollTo(id, anchor: .top)
                    } else if model.recap.available { scroll.scrollTo(thread.id, anchor: .top) }
                    else { scroll.scrollTo(id, anchor: .top) }
                }
                .onChange(of: model.query) { _, value in
                    guard !value.isEmpty else { return }
                    unfolded.insert(focus)
                    scroll.scrollTo(focus, anchor: .top)
                }
            }
        }
    }

    private var conversationHeading: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title = model.heading(for: thread.id) {
                Text(verbatim: title).font(.system(size: 21, weight: .semibold))
                    .lineLimit(2).help(title)
            }
            HStack(spacing: 8) {
                SiteLabel(name: thread.id.site, size: 13)
                if let site = Site(rawValue: thread.id.site) { Text("· " + model.recording[site].profileName) }
                if let id = thread.turns.first?.reference, let day = model.recap.day(id) { Text(" /  " + day.label) }
                Text("· \(thread.turns.count) 轮")
            }
            .font(.system(size: 12)).foregroundStyle(ink.secondary)
            Divider().padding(.top, 10)
        }.padding(.top, 24)
    }

    private var header: some View {
        HStack(spacing: 8) {
            GlyphButton(symbol: "sidebar.left", title: model.sidebarHidden ? "显示侧栏" : "收起侧栏") {
                model.sidebarHidden.toggle()
            }
            if model.recapReturn != nil {
                Button { model.showRecap() } label: {
                    Label("返回回顾", systemImage: "chevron.left").frame(minHeight: 29).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(ink.accent)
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
            if model.recap.available {
                if model.recapReturn == nil { Label("仅本机", systemImage: "lock").font(.callout).foregroundStyle(ink.secondary) }
            } else { SiteLabel(name: thread.id.site, size: 14) }
            if !model.recap.available && (model.query.isEmpty || model.mode != .normal) {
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
                    Label("跳至提问", systemImage: "list.bullet").labelStyle(.iconOnly).frame(minWidth: 23, minHeight: 28)
                }
                .menuStyle(.borderlessButton).fixedSize().help("按提问跳转到对应轮次")
            }
            if model.sidebarHidden {
                Button { model.page = .compare } label: {
                    Label("对比台", systemImage: "rectangle.split.2x1")
                }.buttonStyle(ActionStyle(selected: !model.comparison.ids.isEmpty))
            }
            if model.canManageSamples {
                GlyphButton(symbol: "square.and.arrow.up", title: "导出这段会话 · 合成演练") {
                    model.beginExport(thread.id)
                }
                GlyphButton(symbol: "trash", title: "将会话移到本机废纸篓") {
                    model.askRemoval(.conversation(thread.id))
                }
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
    let reference: Bool
    let single: Bool
    let highlighted: Bool
    let collapsed: Bool
    let reveal: () -> Void
    @Environment(\.ink) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("第 \(index + 1) 轮  ·  我")
                .font(.system(size: 12, weight: highlighted ? .semibold : .regular))
                .foregroundStyle(highlighted ? ink.accent : ink.secondary)
                .accessibilityLabel("第 \(index + 1) 轮，我的提问" + (highlighted ? "，已定位" : ""))
            SearchText(text: turn.prompt, query: model.scope == .answer ? "" : model.query)
                .font(.system(size: reference ? 15 : turn.prompt.utf8.count > 240 ? 17 : 19, weight: .semibold))
                .lineSpacing(reference ? 5 : 6).fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    if highlighted { Capsule().fill(ink.marker).frame(width: 3, height: 18).offset(x: -12) }
                }
                .padding(.top, 9)
            if let answer = turn.answer {
                let long = (reference || !single || answer.utf8.count > 10_000) &&
                    (answer.utf8.count > (reference ? 850 : 1_600) || answer.split(separator: "\n", maxSplits: 12).count > 12)
                HStack(spacing: 7) {
                    if turn.state == "partial" {
                        Label("部分回答", systemImage: "circle.lefthalf.filled")
                    } else { Text("回答") }
                }
                .font(.system(size: 12)).foregroundStyle(ink.secondary).padding(.top, 16)
                Group {
                    if (!long || !collapsed) && answer.utf8.count > 1_600 {
                        LongText(text: answer, query: model.scope == .prompt ? "" : model.query,
                                 reference: reference, locate: highlighted)
                            .frame(maxWidth: .infinity)
                    } else {
                        SearchText(text: long && collapsed ? String(answer.prefix(900)) : answer,
                                   query: model.scope == .prompt ? "" : model.query)
                            .font(.system(size: reference ? 14 : 15, design: answer.hasPrefix("def ") ? .monospaced : .default))
                            .lineSpacing(reference ? 5 : 6).lineLimit(long && collapsed ? 7 : nil)
                            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }
                }
                .accessibilityHint("来自 " + turn.site).padding(.top, 8)
                if long {
                    Button(collapsed ? "展开回答" : "收起回答", action: reveal)
                        .buttonStyle(.link).foregroundStyle(ink.accent)
                        .frame(minHeight: 28).padding(.top, 6)
                }
                HStack(spacing: 8) {
                    if !reference && highlighted && model.query.isEmpty && model.returnedTurn == turn.reference {
                        Text("已定位到原文").foregroundStyle(ink.secondary).font(.system(size: 12))
                    }
                    Spacer(minLength: 0)
                    if reference {
                        AnswerActions(model: model, turn: turn).labelStyle(.iconOnly)
                    } else {
                        AnswerActions(model: model, turn: turn)
                    }
                    RecapToggle(model: model, turn: turn)
                    if !reference && model.canManageSamples {
                        Menu {
                            Button("仅移除这条回答…") { model.askRemoval(.answer(turn.reference)) }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 24, height: 28).contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("更多回答操作")
                    }
                }.padding(.top, 10)
            } else {
                HStack {
                    if turn.state == "removed" {
                        Label("回答已移除", systemImage: "trash")
                        if !reference {
                            Button("查看废纸篓") { model.showingTrash = true }.buttonStyle(.link)
                        }
                    } else {
                        Label(turn.state == "question" ? "这轮只保存了提问" : "没有收到可确认的回答",
                              systemImage: turn.state == "question" ? "text.quote" : "clock")
                    }
                    Spacer()
                    CopyControl(model: model, turn: turn, compact: reference)
                    RecapToggle(model: model, turn: turn)
                }.font(.system(size: 13)).foregroundStyle(ink.secondary)
                .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, reference ? 19 : 24).padding(.bottom, 15)
    }
}
