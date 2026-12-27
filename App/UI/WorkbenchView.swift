import SwiftUI

struct WorkbenchView: View {
    @Bindable var model: Workbench
    var forceContrast = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let ink = Palette(dark: scheme == .dark, strong: forceContrast || contrast == .increased)
        Group {
            switch model.page {
            case .history: HistoryView(model: model)
            case .compare: SavedComparisonView(model: model)
            case .rehearsal: RehearsalView(model: model, trial: model.trial.current)
            case let .browser(site):
                if let browser = model.browsers[site] {
                    WebsiteView(model: model, tab: browser).id(site)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ink.paper)
        .foregroundStyle(ink.text)
        .tint(ink.accent)
        .environment(\.ink, ink)
        .alert("未能完成操作", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
        .alert("切换官网会话？", isPresented: Binding(get: { model.redirect != nil }, set: { if !$0 { model.redirect = nil } }),
               presenting: model.redirect) { target in
            Button("取消", role: .cancel) {}
            Button("打开原会话") {
                if let site = Site(rawValue: target.site) { model.show(site, conversation: target.remote, confirmed: true) }
            }
        } message: { target in
            Text("将离开 \(target.site) 当前页面。请先确认没有未发送的草稿、尚未精选的回答或正在生成的内容。")
        }
    }
}

struct HistoryView: View {
    @Bindable var model: Workbench
    @Environment(\.ink) private var ink
    @FocusState private var searching: Bool

    var body: some View {
        let hits = model.hits
        let selection = hits.first { $0.id == model.selected }
            ?? hits.first { model.selected != nil && $0.thread.turns.contains { $0.id == model.selected } }
            ?? hits.first
        GeometryReader { geo in
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    brand
                    search
                    libraryControls
                    resultList(hits, selected: selection?.id)
                    destinations
                }
                .frame(width: geo.size.width < 980 ? 254 : 292)
                .background(ink.sidebar)
                Rectangle().fill(ink.line).frame(width: 1)
                if model.unreadable {
                    VStack {
                        QuietState(icon: "externaldrive.badge.exclamationmark", heading: "暂时无法读取资料库",
                                   detail: "请检查资料库的位置和权限。原有记录保持不变。")
                        Button("重新读取") { model.refresh() }.buttonStyle(ActionStyle())
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.searching {
                    Text("正在查找本地记录…").foregroundStyle(ink.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let selection {
                    let focus = selection.thread.turns.first(where: { $0.id == model.selected })?.id ?? selection.id
                    ReaderView(model: model, thread: selection.thread, focus: focus)
                        .id(selection.thread.id)
                } else {
                    noSelection
                }
            }
        }
        .onChange(of: model.shouldFocusSearch, initial: true) { _, requested in
            if requested {
                searching = true
                model.shouldFocusSearch = false
            }
        }
    }

    private var brand: some View {
        HStack(spacing: 9) {
            AmberMark().frame(width: 27, height: 29).accessibilityHidden(true)
            Text("AmberKeeper").font(.system(size: 19, weight: .semibold, design: .rounded))
            Spacer()
            if model.mode != .normal {
                Text(model.mode == .preview ? "示例" : "离线")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(ink.secondary)
            }
        }
        .frame(height: 64)
        .padding(.horizontal, 20)
    }

    private var search: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(ink.secondary)
            TextField("搜索本地记录", text: $model.query).textFieldStyle(.plain)
                .focused($searching)
                .onSubmit { searching = false }
                .onExitCommand { model.query = ""; searching = false }
            if !model.query.isEmpty {
                GlyphButton(symbol: "xmark.circle.fill", title: "清空搜索") { model.query = "" }
            } else {
                Text("⇧⌘K").font(.system(size: 11, design: .rounded)).foregroundStyle(ink.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, 10).padding(.trailing, model.query.isEmpty ? 10 : 2)
        .frame(height: 34)
        .background(ink.paper, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(searching ? ink.accent : ink.line, lineWidth: searching ? 2 : 1))
        .padding(.horizontal, 14)
    }

    private var libraryControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 5) {
                ForEach([false, true], id: \.self) { saved in
                    let active = model.savedOnly == saved
                    Button {
                        model.savedOnly = saved
                    } label: {
                        Label(saved ? "精选" : "对话", systemImage: saved ? (active ? "bookmark.fill" : "bookmark") :
                                (active ? "tray.full.fill" : "tray.full"))
                            .font(.system(size: 13, weight: active ? .semibold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .foregroundStyle(active ? ink.text : ink.secondary)
                            .background(active ? ink.paper : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
                Button { model.page = .compare } label: {
                    Label(model.comparison.ids.isEmpty ? "对比" : "对比 \(model.comparison.ids.count)",
                          systemImage: "rectangle.split.2x1")
                        .font(.system(size: 13, weight: .medium))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .foregroundStyle(model.comparison.ids.isEmpty ? ink.secondary : ink.accent)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help("打开对比台 ⇧⌘D")
            }
            HStack(spacing: 6) {
                Menu {
                    Button("全部站点") { model.source = nil }
                    ForEach(Site.allCases, id: \.self) { site in
                        Button(site.rawValue) { model.source = site }
                    }
                } label: { Text(model.source?.rawValue ?? "全部站点") }
                .menuStyle(.borderlessButton).fixedSize().help("筛选来源站点")
                Spacer(minLength: 2)
                if model.query.isEmpty && model.scope == .all {
                    Text(model.savedOnly ? "\(model.hits.count) 条" : "\(model.hits.count) 个会话").monospacedDigit()
                } else {
                    Menu {
                        ForEach(SearchScope.allCases, id: \.self) { scope in
                            Button(scope.rawValue) { model.scope = scope }
                        }
                    } label: { Text(model.scope.rawValue) }
                    .menuStyle(.borderlessButton).fixedSize()
                }
            }
            .frame(height: 25).padding(.horizontal, 4).font(.system(size: 12)).foregroundStyle(ink.secondary)
        }.padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 6)
    }

    private func resultList(_ hits: [HistoryHit], selected: String?) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(hits) { hit in
                        ResultRow(hit: hit, selected: selected == hit.id, numbered: model.savedOnly || hit.term != nil, title: model.savedOnly || hit.term != nil ?
                                  hit.turn.title : hit.thread.title) {
                            model.select(hit.id)
                            searching = false
                        }.id(hit.id)
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 3)
            }
            .onChange(of: selected) { _, id in if let id { scroll.scrollTo(id) } }
            .onMoveCommand { direction in
                if direction == .up || direction == .down { model.move(direction == .up ? -1 : 1) }
            }
        }
    }

    @ViewBuilder private var destinations: some View {
        if model.mode == .normal {
            Rectangle().fill(ink.line).frame(height: 1)
            HStack(spacing: 0) {
                ForEach(Site.allCases, id: \.self) { site in
                    Button { model.show(site) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: site == .chatGPT ? "bubble.left" : site == .claude ? "sun.max" : "water.waves")
                                .font(.system(size: 15))
                            Text(site.rawValue).font(.system(size: 12, weight: .medium))
                        }
                        .frame(maxWidth: .infinity, minHeight: 53).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("前往 \(site.rawValue) 官网")
                }
            }.padding(.horizontal, 8).padding(.vertical, 8)
        } else {
            Label(model.mode == .offline ? "离线阅读 · 仅本机" : "示例数据 · 不连接官网", systemImage: "internaldrive")
                .font(.system(size: 12)).foregroundStyle(ink.secondary).padding(15)
        }
    }

    private var noSelection: some View {
        let filtered = !model.query.isEmpty || model.source != nil || model.savedOnly
        return VStack {
            if !filtered {
                QuietState(icon: "tray", heading: "从一次提问开始", detail: model.mode == .normal ?
                          "打开常用的官网，选择保存范围。新提问会出现在这里。" : "当前没有本地对话。")
                if model.mode == .normal {
                    HStack { ForEach(Site.allCases, id: \.self) { site in
                        Button(site.rawValue) { model.show(site) }.buttonStyle(ActionStyle())
                    } }
                }
            } else {
                QuietState(icon: "magnifyingglass", heading: "没有匹配的记录",
                           detail: "可以换个关键词，或检查当前的站点和筛选条件。")
                Button("显示全部对话") { model.clearFilters() }.buttonStyle(ActionStyle())
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ResultRow: View {
    let hit: HistoryHit
    let selected: Bool
    let numbered: Bool
    let title: String
    let choose: () -> Void
    @Environment(\.ink) private var ink
    @State private var hovering = false

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.system(size: 14, weight: selected ? .semibold : .medium))
                    .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if let excerpt = hit.excerpt, excerpt != title {
                    Text(excerpt).font(.system(size: 12)).lineLimit(2).multilineTextAlignment(.leading)
                        .foregroundStyle(ink.secondary)
                }
                HStack(spacing: 7) {
                    SiteLabel(name: hit.turn.site, size: 12)
                    Text("·")
                    Text(!numbered ? "\(hit.thread.turns.count) 轮" :
                            "第 \((hit.thread.turns.firstIndex { $0.id == hit.turn.id } ?? 0) + 1) 轮")
                    Spacer()
                    if numbered ? hit.turn.state == "kept" : hit.thread.turns.contains(where: { $0.state == "kept" }) {
                        Image(systemName: "bookmark.fill").foregroundStyle(ink.accent)
                            .accessibilityLabel("已精选")
                    }
                }
                .foregroundStyle(selected ? ink.accent : ink.secondary).font(.system(size: 12))
            }
            .padding(.vertical, 12).padding(.horizontal, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? ink.selected : hovering ? ink.hover : .clear, in: RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .leading) {
                if selected { Capsule().fill(ink.marker).frame(width: 3, height: 26) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .help(title).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
