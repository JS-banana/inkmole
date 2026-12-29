import SwiftUI

struct RecapToggle: View {
    let model: Workbench
    let turn: LocalTurn

    var body: some View {
        if model.recap.available {
            let included = model.recap.contains(turn.reference)
            GlyphButton(symbol: included ? "checkmark" : "plus",
                        title: included ? "从回顾移除，仍保留原话" : "加入回顾", active: included) {
                model.toggleRecap(turn)
            }
        }
    }
}

struct RecapView: View {
    let model: Workbench
    @Environment(\.ink) private var ink

    var body: some View {
        let entries = model.recapEntries
        VStack(spacing: 0) {
            header
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Text(model.recap.title)
                            .font(.custom("Songti SC", size: 30).weight(.bold))
                            .padding(.bottom, 10)
                        Text("\(entries.count) 处原话 · \(Set(entries.map(\.site)).count) 个站点")
                            .font(.system(size: 12)).foregroundStyle(ink.secondary).padding(.bottom, 22)
                        if entries.isEmpty {
                            QuietState(icon: "text.quote", heading: "还没有加入原话",
                                       detail: "从记录中选择一轮，点加号就能在这里一起回看。")
                                .frame(maxWidth: .infinity)
                        }
                        ForEach(entries) { entry in
                            RecapRow(model: model, entry: entry).id(entry.id)
                        }
                        afterword
                    }
                    .frame(maxWidth: 744, alignment: .leading)
                    .padding(.horizontal, 28).padding(.top, 33).padding(.bottom, 48)
                    .frame(maxWidth: .infinity)
                }
                .onAppear {
                    if let id = model.recapAnchor, entries.contains(where: { $0.id == id }) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }.background(ink.paper)
    }

    private var header: some View {
        @Bindable var recap = model.recap
        return ZStack {
            HStack {
                Label("本机示例 · 退出即清空", systemImage: "lock")
                    .font(.system(size: 12)).foregroundStyle(ink.secondary)
                Spacer()
                Button { model.library() } label: {
                    Label("加原话", systemImage: "plus").frame(minHeight: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(ink.accent)
            }
            Picker("回顾内容", selection: $recap.mineOnly) {
                Text("问答").tag(false)
                Text("只看我说的").tag(true)
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
        }.padding(.horizontal, 20).frame(height: 48)
    }

    private var afterword: some View {
        TimelineRow(label: "后来", last: true) {
            HStack {
                Label("我的后记", systemImage: "pencil.line")
                Spacer()
                Button { model.editNote = model.recap.edit } label: {
                    Label("编辑", systemImage: "pencil").frame(minHeight: 28).contentShape(Rectangle())
                }.buttonStyle(.plain).help("编辑我的后记")
            }
            .foregroundStyle(ink.bookmark).font(.system(size: 13, weight: .medium))
            Text(verbatim: model.recap.note.isEmpty ? "写下后来做的决定，或仍没想清楚的事。" : model.recap.note)
                .font(.custom("Songti SC", size: 19)).lineSpacing(8)
                .foregroundStyle(model.recap.note.isEmpty ? ink.secondary : ink.text)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }
}

private struct TimelineRow<Content: View>: View {
    let label: String
    var last = false
    @ViewBuilder let content: () -> Content
    @Environment(\.ink) private var ink

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(label).font(.system(size: 13)).foregroundStyle(ink.secondary)
                .frame(width: 84, height: 30, alignment: .trailing)
            ZStack(alignment: .top) {
                Rectangle().fill(ink.line).frame(width: 1).padding(.top, 15).padding(.bottom, -15)
                    .opacity(last ? 0 : 1)
                Circle().fill(last ? ink.bookmark : ink.paper)
                    .overlay(Circle().stroke(last ? ink.bookmark : ink.accent, lineWidth: 1.2))
                    .frame(width: 8, height: 8).padding(.top, 11)
            }.frame(width: 48).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 24)
        }
    }
}

private struct RecapRow: View {
    let model: Workbench
    let entry: Recap.Entry
    @Environment(\.ink) private var ink

    var body: some View {
        TimelineRow(label: entry.day?.label ?? "时间未知") {
            HStack(spacing: 6) {
                SiteLabel(name: entry.site, size: 12)
                Text("· 第 \(entry.number) 轮").font(.system(size: 12))
                Spacer()
                actions
                GlyphButton(symbol: "arrow.up.right", title: "查看 \(entry.site) 第 \(entry.number) 轮原文") {
                    model.followReference(entry.id)
                }
                GlyphButton(symbol: "xmark", title: "从回顾移除，保留原话和后记") {
                    if let source = model.history.turn(entry.id) { model.toggleRecap(source) }
                }
            }.foregroundStyle(ink.secondary)
            Text(verbatim: entry.prompt).font(.system(size: 16)).textSelection(.enabled)
                .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
            if let answer = entry.answer {
                Text(verbatim: answer).font(.system(size: 14)).foregroundStyle(ink.secondary)
                    .lineSpacing(5).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            if let message {
                Label(message, systemImage: "circle.lefthalf.filled").font(.system(size: 12))
                    .foregroundStyle(ink.bookmark)
            }
        }
    }

    private var message: String? {
        switch entry.state {
        case .partial: "仅保留片段"
        case .question: "当时未保存回答"
        case .unconfirmed: "回答未确认"
        case .removed: "回答已移除"
        case .complete, nil: nil
        }
    }

    private var actions: some View {
        Menu {
            if let source = model.history.turn(entry.id) {
                Button("复制提问") { _ = model.copy(.question, of: source) }
                if entry.answer != nil {
                    Button("复制回答") { _ = model.copy(.answer, of: source) }
                    if source.finished {
                        Button(source.state == "kept" ? "取消精选" : "标为精选") {
                            if source.state == "kept" { model.unmark(source) } else { model.keep(source) }
                        }
                    }
                    let chosen = model.comparison.ids.contains(source.reference)
                    Button(chosen ? "移出对比" : "加入对比") { model.toggleComparison(source) }
                        .disabled(!chosen && model.comparison.ids.count >= 3)
                    Button("打开对比台") { model.page = .compare }
                }
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 26, height: 28).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("原话操作").help("原话操作")
    }
}

struct NoteEditor: View {
    let model: Workbench
    let edit: Recap.Edit
    @State private var draft: String
    @FocusState private var focused: Bool
    @Environment(\.ink) private var ink

    init(model: Workbench, edit: Recap.Edit) {
        self.model = model
        self.edit = edit
        _draft = State(initialValue: model.recap.note)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("我的后记", systemImage: "pencil.line").font(.headline).foregroundStyle(ink.bookmark)
            TextEditor(text: $draft)
                .font(.custom("Songti SC", size: 18)).lineSpacing(6).focused($focused)
                .scrollContentBackground(.hidden)
                .padding(12).background(ink.paper, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(focused ? ink.accent : ink.line))
                .frame(height: 182).accessibilityLabel("后记正文")
            Text("独立于原话。仅在本次示例中保留，锁定、换空间或退出后清空。")
                .font(.system(size: 12)).foregroundStyle(ink.secondary)
            HStack {
                Spacer()
                Button("取消") { model.editNote = nil }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button("保留后记") {
                    if model.recap.confirm(draft, editing: edit) { model.editNote = nil }
                }.buttonStyle(ActionStyle(primary: true)).keyboardShortcut(.return, modifiers: .command)
            }
        }
        .frame(width: 448).padding(22).background(ink.chrome).foregroundStyle(ink.text)
        .onAppear { focused = true }
        .onDisappear { draft = "" }
    }
}
