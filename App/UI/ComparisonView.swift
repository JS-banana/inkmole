import SwiftUI

private struct ComparisonHeader<Actions: View>: View {
    let title: String
    let backTitle: String
    let back: () -> Void
    @ViewBuilder var actions: () -> Actions
    @Environment(\.ink) private var ink

    var body: some View {
        HStack(spacing: 17) {
            Button(action: back) { Label(backTitle, systemImage: "chevron.left") }
                .buttonStyle(ActionStyle())
            Text(title).font(.system(size: 16, weight: .semibold))
            Spacer()
            actions()
        }
        .padding(.horizontal, 23).frame(height: 62)
        Rectangle().fill(ink.line).frame(height: 1)
    }
}

private struct AnswerColumns<Key: Hashable & Sendable, Content: View>: View {
    let keys: [Key]
    let labels: [String]
    var warnings: Set<Int> = []
    @ViewBuilder var column: (Int) -> Content
    @Environment(\.ink) private var ink
    @State private var pair = ComparisonPair<Key>()

    var body: some View {
        GeometryReader { geometry in
            let visible = pair.columns(keys, width: geometry.size.width)
            VStack(spacing: 0) {
                if visible.count < keys.count, let left = keys.firstIndex(of: visible[0]) {
                    controls(left: left, right: visible[1])
                }
                HStack(spacing: 0) {
                    ForEach(visible, id: \.self) { key in
                        if let index = keys.firstIndex(of: key) {
                            if key != visible.first { Rectangle().fill(ink.line).frame(width: 1) }
                            column(index).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        }
                    }
                }.padding(.horizontal, 8)
            }
        }
        .onChange(of: keys) { _, current in pair.reconcile(current) }
    }

    @ViewBuilder private func controls(left: Int, right: Key) -> some View {
        HStack(spacing: 16) {
            Menu {
                ForEach(labels.indices, id: \.self) { i in
                    Button(labels[i]) { pair.pin(keys[i], in: keys) }
                }
            } label: {
                Label("左侧固定  " + labels[left], systemImage: "pin.fill")
            }
            .menuStyle(.borderlessButton).fixedSize().help("选择左侧固定的回答")
            Spacer(minLength: 0)
            Text("右侧对照").foregroundStyle(ink.secondary)
            HStack(spacing: 3) {
                ForEach(labels.indices.filter { $0 != left }, id: \.self) { i in
                    Button { pair.show(keys[i], in: keys) } label: {
                        HStack(spacing: 5) {
                            if warnings.contains(i) {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(ink.error)
                            }
                            Text(labels[i]).foregroundStyle(warnings.contains(i) ? ink.error : right == keys[i] ? ink.accent : ink.text)
                        }.frame(minHeight: 28).padding(.horizontal, 10)
                            .foregroundStyle(right == keys[i] ? ink.accent : ink.text)
                            .background(right == keys[i] ? ink.paper : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(right == keys[i] ? .isSelected : [])
                    .accessibilityLabel("右侧显示 " + labels[i])
                }
            }.padding(3).background(ink.hover, in: RoundedRectangle(cornerRadius: 10))
        }
        .lineLimit(1).font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 26).frame(height: 52)
        Rectangle().fill(ink.line).frame(height: 1)
    }
}

private struct SharedQuestion: View {
    let text: String
    @Environment(\.ink) private var ink
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "text.quote").foregroundStyle(ink.accent).font(.system(size: 19)).accessibilityHidden(true)
            if text.count > 140 || text.split(separator: "\n").count > 3 {
                ScrollView {
                    Text(verbatim: text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 85)
            } else {
                Text(verbatim: text).font(.system(size: 18, weight: .medium)).lineSpacing(4).textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 28).padding(.vertical, 18).background(ink.sidebar)
    }
}

struct SavedComparisonView: View {
    @Bindable var model: Workbench
    @Environment(\.ink) private var ink

    var body: some View {
        let turns = model.comparison.turns(in: model.history)
        let common = Comparison.sharedQuestion(turns)
        VStack(spacing: 0) {
            ComparisonHeader(title: "对比台", backTitle: "本地记录", back: { model.library() }) {
                Text("仅在本机对照").font(.system(size: 12)).foregroundStyle(ink.secondary)
                Button { model.page = .rehearsal } label: {
                    Label("同题演练", systemImage: "play.rectangle")
                }.buttonStyle(ActionStyle()).help("仅在本机模拟，不发送至官网")
            }
            if model.comparison.choiceRemoved {
                Label("之前选用的回答已移除", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(ink.secondary).padding(.vertical, 8)
            }
            if let common { SharedQuestion(text: common) }
            if turns.isEmpty {
                Spacer()
                QuietState(icon: "rectangle.split.2x1", heading: "把值得比较的回答放在一起",
                           detail: "在任一回答旁点“加入对比”，可以并排阅读最多三条。不同问题会各自保留原文。")
                Button("去挑选回答") { model.library() }.buttonStyle(ActionStyle(primary: true))
                Spacer()
            } else {
                if common == nil && turns.count > 1 {
                    Text("这些回答来自不同提问，请对照各自的原文。")
                        .font(.system(size: 13)).foregroundStyle(ink.secondary).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 35).padding(.vertical, 15).background(ink.sidebar)
                }
                let titles = turns.enumerated().map { index, turn in
                    let repeated = turns.filter { $0.site == turn.site }.count > 1
                    let position = model.history.position(of: turn) ?? 1
                    if repeated && common == nil {
                        let title = String(turn.title.prefix(5))
                        return "\(index + 1) · \(title)" + (turn.title.count > 5 ? "…" : "")
                    }
                    let label = repeated ? "\(index + 1) · \(turn.site) · 第 \(position) 轮" : turn.site
                    return label + (turn.state == "kept" ? " · 精选" : "")
                }
                AnswerColumns(keys: turns.map(\.reference), labels: titles) { index in
                    let turn = turns[index]
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            SiteLabel(name: turn.site, size: 15)
                            if let number = model.history.position(of: turn) {
                                Text("第 \(number) 轮").font(.system(size: 12)).foregroundStyle(ink.secondary)
                            }
                            if turn.state == "partial" {
                                Text(turn.savedLabel).font(.system(size: 12)).foregroundStyle(ink.secondary)
                            }
                            Spacer()
                            if model.canManageSamples && turn.finished {
                                let chosen = model.comparison.chosen == turn.reference
                                GlyphButton(symbol: chosen ? "checkmark.circle.fill" : "checkmark.circle",
                                            title: chosen ? "取消本次选用" : "本次演练选用", active: chosen) {
                                    model.chooseSample(turn)
                                }
                            }
                            GlyphButton(symbol: "xmark", title: "移出 " + turn.site + " 的第 " +
                                        String(model.history.position(of: turn) ?? 1) + " 轮回答") {
                                model.toggleComparison(turn)
                            }
                        }
                        ScrollView {
                            VStack(alignment: .leading, spacing: 17) {
                                if common == nil {
                                    Text(verbatim: turn.prompt).font(.system(size: 16, weight: .semibold)).lineSpacing(5)
                                    Rectangle().fill(ink.line).frame(height: 1)
                                }
                                ComparedAnswer(text: turn.answer ?? "")
                            }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                        }
                        .frame(maxHeight: .infinity)
                        .modifier(OverflowEdge(background: ink.paper))
                        HStack {
                            Button("回到原文") { model.focus(turn) }.buttonStyle(ActionStyle())
                                .accessibilityLabel("回到 " + turn.site + " 的原文，第 " + String(model.history.position(of: turn) ?? 1) + " 轮")
                            Spacer(minLength: 4)
                            AnswerActions(model: model, turn: turn, offersComparison: false)
                        }
                        .padding(.top, 12).overlay(alignment: .top) { Rectangle().fill(ink.line).frame(height: 1) }
                    }.padding(20).id(turn.reference)
                }
                if turns.count < 3 {
                    Divider()
                    Button("继续选择回答  ·  \(turns.count)/3") { model.library() }
                        .buttonStyle(ActionStyle()).padding(14)
                }
            }
        }
    }
}

struct RehearsalView: View {
    let model: Workbench
    @Bindable var trial: Rehearsal
    @Environment(\.ink) private var ink
    @State private var reset = false

    var body: some View {
        VStack(spacing: 0) {
            ComparisonHeader(title: "同题演练", backTitle: trial.parent == nil ? "对比台" : "回到原对比", back: {
                if trial.parent == nil { model.page = .compare }
                else { model.trial.backToGroup() }
            }) {
                Label("本机模拟 · 不发往官网", systemImage: "play.rectangle")
                    .font(.system(size: 13)).foregroundStyle(ink.secondary)
                if trial.phase == .results || trial.parent != nil {
                    Button("重新开始") { reset = true }.buttonStyle(ActionStyle())
                }
            }
            switch trial.phase {
            case .draft: form
            case .preview:
                if let request = trial.request { preview(request) }
            case .results:
                if let request = trial.request {
                    SharedQuestion(text: request.question)
                    let sites = trial.visibleTargets
                    let warnings = Set(sites.indices.filter { index in
                        switch trial.outcomes[sites[index]] {
                        case .failed, .unconfirmed, .stopped: true
                        default: false
                        }
                    })
                    AnswerColumns(keys: sites, labels: sites.map(trial.label), warnings: warnings) { index in
                        TrialColumn(trial: trial, site: sites[index])
                    }
                }
            }
        }
        .alert("重新开始演练？", isPresented: $reset) {
            Button("保留当前内容", role: .cancel) {}
            Button("重新开始") { trial.reset() }
        } message: { Text("当前演练及其结果不会保存。已存回答不受影响。") }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(trial.parent == nil ? "同一个问题，几种看法" : "只向 \(trial.parent?.rawValue ?? "") 追问")
                    .font(.system(size: 25, weight: .semibold))
                if let excerpt = trial.parentExcerpt {
                    Text(verbatim: "原回答摘录 · 仅在本机供参考\n" + excerpt)
                        .font(.system(size: 14)).lineSpacing(5).foregroundStyle(ink.secondary)
                } else {
                    Text("演练只用示例回答。改写提问后，接收端会显示收到的字节数。")
                        .foregroundStyle(ink.secondary)
                }
                TextEditor(text: $trial.draft)
                    .font(.system(size: 16)).lineSpacing(6)
                    .scrollContentBackground(.hidden).padding(12)
                    .frame(height: 150)
                    .background(ink.paper, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(ink.secondary))
                    .accessibilityLabel("本次提问")
                if trial.parent == nil {
                    Text("选择两个或三个目标").font(.headline)
                    HStack(spacing: 12) {
                        ForEach(trial.availableSites, id: \.self) { site in
                            let chosen = trial.targets.contains(site)
                            Button {
                                if chosen { trial.targets.remove(site) } else { trial.targets.insert(site) }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                    SiteLabel(name: site.rawValue)
                                }.frame(minWidth: 100, minHeight: 33)
                            }.buttonStyle(ActionStyle(selected: chosen)).accessibilityAddTraits(chosen ? .isSelected : [])
                        }
                    }
                    Picker("最后一路的演练状态", selection: $trial.scenario) {
                        ForEach(Rehearsal.Scenario.allCases, id: \.self) { value in
                            Text(value.rawValue).tag(value)
                        }
                    }.pickerStyle(.segmented).frame(maxWidth: 500, alignment: .leading)
                }
                HStack {
                    Text(trial.parent == nil ? "仅传递本次输入，不附带历史或其他站点的回答。" :
                         "本机只核对本次追问的字节数，不发送上方摘录。")
                        .font(.system(size: 13)).foregroundStyle(ink.secondary)
                    Spacer()
                    Button("预览发送范围") { trial.prepare() }
                        .buttonStyle(ActionStyle(primary: true)).disabled(!trial.canPreview)
                }.padding(.top, 10)
            }.frame(maxWidth: 660, alignment: .leading).padding(.horizontal, 38).padding(.vertical, 53)
        }
    }

    private func preview(_ request: Rehearsal.Request) -> some View {
        VStack(alignment: .leading, spacing: 21) {
            Text("确认这次演练").font(.system(size: 23, weight: .semibold))
            HStack(spacing: 24) {
                ForEach(request.targets, id: \.self) { site in SiteLabel(name: site.rawValue, size: 15) }
            }
            ScrollView {
                Text(verbatim: request.question).font(.system(size: 16)).lineSpacing(7)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }.padding(22).background(ink.sidebar, in: RoundedRectangle(cornerRadius: 12))
            Text(request.parent == nil ? "每个目标仅收到上面的文字。未连接真实账号，不消耗模型额度，退出后不留存。" :
                 "只演练当前分支，接收端仅回显这次追问的字节数。不附带原回答或其他列的内容。")
                .font(.system(size: 13)).foregroundStyle(ink.secondary)
            HStack {
                Button("返回编辑") { trial.edit() }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Spacer()
                Button("模拟发送给 \(request.targets.count) 个目标") { trial.start() }.buttonStyle(ActionStyle(primary: true))
            }
        }.frame(maxWidth: 660, maxHeight: 500, alignment: .leading).padding(38)
    }
}

private struct TrialColumn: View {
    let trial: Rehearsal
    let site: Site
    @Environment(\.ink) private var ink
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                SiteLabel(name: site.rawValue, size: 15)
                Spacer()
                if trial.adopted == site {
                    Label("已选用", systemImage: "checkmark.circle.fill").foregroundStyle(ink.accent)
                } else if case .answered = trial.outcomes[site] {
                    Text("已完成").foregroundStyle(ink.secondary)
                }
            }.frame(height: 31)
            switch trial.outcomes[site] {
            case .answered(let text):
                ScrollView {
                    ComparedAnswer(text: text)
                }
                .frame(maxHeight: .infinity)
                HStack {
                    if trial.parent == nil {
                        Button(trial.adopted == site ? "演练已选用" : "演练选用") { trial.choose(site) }
                            .buttonStyle(ActionStyle(selected: trial.adopted == site))
                            .accessibilityLabel("选用 " + site.rawValue + " 的演练回答")
                            .help("仅用于这次演练，不会加入精选")
                        Button("只追问它") { trial.follow(site) }.buttonStyle(ActionStyle())
                            .accessibilityLabel("只向 " + site.rawValue + " 追问")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12).overlay(alignment: .top) { Rectangle().fill(ink.line).frame(height: 1) }
            case .running:
                Text("正在接收提问…").foregroundStyle(ink.secondary)
                Button("停止这一路") { trial.stop(site) }.buttonStyle(ActionStyle())
                    .accessibilityLabel("停止 " + site.rawValue + " 演练")
                Spacer()
            case .unconfirmed:
                Label("结果未确认", systemImage: "questionmark.circle")
                    .foregroundStyle(ink.accent)
                Text("可能已经送达。真实发送时应先核实回执，避免重复发送或计费。此处不提供重试。")
                    .font(.system(size: 14)).foregroundStyle(ink.secondary).lineSpacing(6)
                Spacer()
            case .stopped, .failed:
                Label(trial.outcomes[site] == .failed ? "未送达" : "已停止", systemImage: "exclamationmark.circle")
                    .foregroundStyle(ink.error)
                Text(trial.parent == nil ? "其他目标不受影响。重试只会向这一列发送原问题。" :
                     "重试只会向本分支发送刚才的追问。")
                    .font(.system(size: 14)).foregroundStyle(ink.secondary).lineSpacing(6)
                Button("仅重试 \(site.rawValue)") { trial.retry(site) }.buttonStyle(ActionStyle())
                Spacer()
            case nil: Spacer()
            }
        }.padding(20)
    }
}

/// Keep the same plain text in saved and rehearsed columns, with a short opening line as lead.
private struct ComparedAnswer: View {
    let text: String
    var body: some View {
        content.font(.system(size: 15)).lineSpacing(6).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var content: Text {
        guard let split = text.prefix(40).range(of: "\n\n"),
              !text[..<split.lowerBound].contains(where: { $0.isNewline || "。！？.!?".contains($0) }) else {
            return Text(verbatim: text)
        }
        var lead = AttributedString(text[..<split.lowerBound])
        lead.font = .system(size: 18, weight: .semibold)
        return Text(lead + AttributedString(text[split.lowerBound...]))
    }
}
