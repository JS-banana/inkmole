import SwiftUI

struct WorkbenchView: View {
    @Bindable var model: Workbench
    var forceContrast = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let ink = Palette(dark: scheme == .dark, strong: forceContrast || contrast == .increased)
        GeometryReader { geometry in
            let layout = LookupLayout(width: geometry.size.width)
            let covered = model.lookingUp && !layout.sideBySide
            let visible = model.displayedSites(width: geometry.size.width)
            VStack(spacing: 0) {
                WindowBar(model: model, width: geometry.size.width, compactLookup: covered, paired: visible.count == 2)
                if visible.count == 2 {
                    PairSources(model: model, sites: visible)
                }
                ZStack(alignment: .trailing) {
                    if !model.browsers.isEmpty {
                        WebsiteView(tabs: model.browsers, visible: visible, restoring: !model.lookingUp)
                            .background(visible.count == 2 ? ink.line : ink.paper)
                            .padding(.trailing, model.lookingUp && !covered ? layout.referenceWidth : 0)
                            .accessibilityHidden(visible.isEmpty)
                            .allowsHitTesting(!visible.isEmpty)
                    }
                    switch model.page {
                    case .start: StartView(model: model)
                    case .web:
                        if model.lookingUp {
                            LookupView(model: model, compact: covered)
                                .frame(width: layout.referenceWidth)
                        }
                    case .history: HistoryView(model: model)
                    case .recap: RecapView(model: model)
                    case .compare: SavedComparisonView(model: model)
                    case .rehearsal: RehearsalView(model: model, trial: model.trial.current)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(model.visibilityID)
        .background(ink.paper)
        .foregroundStyle(ink.text)
        .tint(ink.accent)
        .environment(\.ink, ink)
        .modifier(RemovalConfirmation(model: model))
        .sheet(isPresented: $model.showingTrash) {
            TrashSheet(model: model).environment(\.ink, ink).tint(ink.accent)
        }
        .sheet(item: $model.exportRequest) { request in
            ExportSheet(model: model, request: request).environment(\.ink, ink).tint(ink.accent)
        }
        .sheet(item: $model.editNote) { edit in
            NoteEditor(model: model, edit: edit).environment(\.ink, ink).tint(ink.accent)
        }
        .sheet(isPresented: $model.choosingPartner) {
            PairChooser(model: model).environment(\.ink, ink).tint(ink.accent)
        }
        .sheet(isPresented: $model.showingSettings) {
            RecordSettings(model: model).environment(\.ink, ink).tint(ink.accent)
        }
        .sheet(item: $model.editRule) { edit in
            RuleEditor(rule: model.recording[edit.site], edit: edit, close: { model.editRule = nil })
                .environment(\.ink, ink).tint(ink.accent)
        }
        .alert("未能完成操作", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(model.problem ?? "")
        }
        .alert("切换官网会话？", isPresented: Binding(get: { model.redirect != nil }, set: { if !$0 { model.redirect = nil } }),
               presenting: model.redirect) { target in
            Button("取消", role: .cancel) {}
            Button("打开原会话") {
                model.confirmRedirect(target)
            }
        } message: { target in
            Text("将离开 \(target.site) 当前页面。请先确认没有未发送的草稿、尚未精选的回答或正在生成的内容。")
        }
    }
}

struct HistoryView: View {
    @Bindable var model: Workbench
    @Environment(\.ink) private var ink
    @State private var confirmCreation = false

    var body: some View {
        let hits = model.hits
        let selection = model.resultPosition.map { hits[$0 - 1] }
        GeometryReader { geo in
            HStack(spacing: 0) {
                if !model.sidebarHidden || selection == nil || model.unreadable || model.missingLibrary {
                    VStack(spacing: 0) {
                        brand
                        RecordList(model: model, lookup: false, compactDates: geo.size.width < 980)
                        destinations
                    }
                    .frame(width: geo.size.width < 980 ? 244 : 286)
                    .background(ink.sidebar)
                    Rectangle().fill(ink.line).frame(width: 1)
                }
                if model.loadingHistory {
                    ProgressView("正在读取本机记录…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.missingLibrary {
                    MissingLibrary(canCreate: model.mode == .normal, retry: model.refresh,
                                   browse: { model.show($0) }, create: { confirmCreation = true })
                        .alert("新建空资料库？", isPresented: $confirmCreation) {
                            Button("取消", role: .cancel) {}
                            Button("新建空资料库") { model.createLibrary() }
                        } message: {
                            Text("仅在首次使用时新建。如果这里曾经有记录，请取消并检查原位置。新库不会恢复旧内容。")
                        }
                } else if model.unreadable {
                    VStack {
                        QuietState(icon: "externaldrive.badge.exclamationmark", heading: "暂时无法读取资料库",
                                   detail: "请检查原位置和访问权限。已暂停保存，不会自动创建或覆盖资料库。")
                        Button("重新读取") { model.refresh() }.buttonStyle(ActionStyle())
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.searching {
                    Text("正在查找本地记录…").foregroundStyle(ink.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let selection {
                    let focus = selection.thread.turns.first(where: { $0.reference == model.selected })?.reference ?? selection.id
                    ReaderView(model: model, thread: selection.thread, focus: focus)
                        .id(selection.thread.id)
                } else {
                    noSelection
                }
            }
        }
    }

    private var brand: some View {
        HStack(spacing: 8) {
            Text("本机记录").font(.system(size: 16, weight: .semibold))
            Spacer(minLength: 0)
            let count = model.comparison.ids.count
            if model.canManageSamples {
                HStack(spacing: 2) {
                    GlyphButton(symbol: "rectangle.split.2x1", title: "打开对比台 ⇧⌘D · 已选 \(count) 条", active: count > 0) {
                        model.page = .compare
                    }
                    GlyphButton(symbol: model.trashItems.isEmpty ? "trash" : "trash.fill", title: "本机废纸篓") {
                        model.showingTrash = true
                    }
                    GlyphButton(symbol: "square.and.arrow.up", title: "导出全部可见会话 · 合成演练") {
                        model.beginExport(nil)
                    }.disabled(model.history.rows.isEmpty)
                }
            } else {
                Button { model.page = .compare } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "rectangle.split.2x1")
                        Text(count == 0 ? "对比台" : "对比 \(count)")
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(count > 0 ? ink.accent : ink.secondary)
                    .padding(.horizontal, 9).frame(minHeight: 30)
                    .background(count > 0 ? ink.selected : ink.paper, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(ink.line))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("打开对比台 ⇧⌘D")
            }
        }
        .frame(height: 56).padding(.horizontal, 16)
    }

    @ViewBuilder private var destinations: some View {
        Rectangle().fill(ink.line).frame(height: 1)
        if model.mode != .normal {
            Label(model.mode == .offline ? "离线阅读 · 仅本机" : "示例数据 · 不连接官网",
                  systemImage: model.mode == .offline ? "internaldrive" : "square.on.square.dashed")
                .font(.system(size: 12)).foregroundStyle(ink.secondary).frame(height: 41)
        }
    }

    private var noSelection: some View {
        let filtered = model.hasFilters
        return VStack {
            if !filtered {
                BrandMark().frame(width: 72, height: 72)
                Text("还没有本地对话").font(.system(size: 19, weight: .semibold)).padding(.top, 8)
                Text(model.mode == .normal ? "打开常用的官网，选择保存范围。新提问会出现在这里。" :
                        model.mode == .preview ? "这是空白示例，未连接任何官网。" : "离线阅读只显示已保存在这台 Mac 上的记录。")
                    .font(.system(size: 14)).foregroundStyle(ink.secondary).padding(.bottom, 12)
                    .multilineTextAlignment(.center).frame(maxWidth: 340)
                if model.mode == .normal {
                    HStack { ForEach(Site.allCases, id: \.self) { site in
                        Button { model.show(site) } label: { SiteLabel(name: site.rawValue) }.buttonStyle(ActionStyle())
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

struct MissingLibrary: View {
    let canCreate: Bool
    let retry: () -> Void
    let browse: (Site) -> Void
    let create: () -> Void
    @Environment(\.ink) private var ink

    var body: some View {
        VStack(spacing: 12) {
            QuietState(icon: "externaldrive.badge.questionmark", heading: "未找到本机资料库",
                       detail: canCreate ? "若以前保存过记录，请检查原位置后重新读取。首次使用可以新建空库，已有目录不会被覆盖。" :
                                           "离线模式只打开原有资料库。请检查原位置后重新读取。")
            HStack(spacing: 12) {
                Button("重新读取", action: retry).buttonStyle(ActionStyle(primary: true))
                if canCreate {
                    Button("新建空资料库…", action: create).buttonStyle(ActionStyle())
                    Menu("仅浏览官网") {
                        ForEach(Site.allCases, id: \.self) { site in
                            Button(site.rawValue) { browse(site) }
                        }
                    }.fixedSize()
                }
            }
            DisclosureGroup("查看原资料库路径") {
                Text(verbatim: "~/Library/Application Support/" + RecordStore.relativePath)
                    .font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12)).foregroundStyle(ink.secondary).fixedSize()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ResultRow: View {
    let model: Workbench
    let hit: HistoryHit
    let selected: Bool
    let numbered: Bool
    let compactDates: Bool
    let title: String
    let choose: () -> Void
    @Environment(\.ink) private var ink
    @State private var hovering = false

    var body: some View {
        let snippet = hit.excerpt(displaying: title)
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 4) {
                SearchText(text: title, query: hit.scope == .answer ? "" : hit.term ?? "")
                    .font(.system(size: 14, weight: selected ? .semibold : .medium))
                    .lineLimit(hit.term != nil || snippet == nil ? 2 : 1).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let snippet, snippet != title {
                    SearchText(text: snippet, query: hit.term ?? "")
                        .font(.system(size: 12)).lineLimit(hit.term == nil ? 1 : 2)
                        .multilineTextAlignment(.leading).foregroundStyle(ink.secondary)
                }
                HStack(spacing: 5) {
                    SiteLabel(name: hit.turn.site, size: 12).fixedSize()
                    Text("·")
                    Text(!numbered ? "\(hit.thread.turns.count) 轮" :
                            "第 \((hit.thread.turns.firstIndex { $0.id == hit.turn.id } ?? 0) + 1) 轮")
                    Spacer(minLength: 0)
                    if let day = model.recap.day(hit.id) {
                        Text(compactDates ? "\(day.month)/\(day.day)" : day.label)
                            .fixedSize().accessibilityLabel(day.label)
                    }
                    if numbered ? hit.turn.state == "kept" : hit.thread.turns.contains(where: { $0.state == "kept" }) {
                        Image(systemName: "bookmark.fill").foregroundStyle(ink.bookmark)
                            .accessibilityLabel(numbered ? "已精选" : "此会话含精选回答")
                            .help(numbered ? "已精选" : "此会话含精选回答")
                    }
                }
                .foregroundStyle(selected ? ink.accent : ink.secondary).font(.system(size: 12)).lineLimit(1)
            }
            .padding(.vertical, 9).padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? ink.selected : hovering ? ink.hover : .clear, in: RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .leading) {
                if selected { Capsule().fill(ink.marker).frame(width: 3, height: 22) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .help(title).accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            Button("查看原文", action: choose)
            if model.canManageSamples && !model.lookingUp {
                Button("导出这段会话…") { model.beginExport(hit.thread.id) }
                Button("把会话移到废纸篓…") { model.askRemoval(.conversation(hit.thread.id)) }
                Divider()
            }
            if numbered || hit.thread.turns.count == 1 {
                if model.recap.available {
                    Button(model.recap.contains(hit.id) ? "从回顾移除" : "加入回顾") { model.toggleRecap(hit.turn) }
                }
                if hit.turn.finished {
                    let kept = hit.turn.state == "kept"
                    Button(kept ? "取消精选" : "标为精选") {
                        if kept { model.unmark(hit.turn) } else { model.keep(hit.turn) }
                    }
                }
                if hit.turn.answer != nil {
                    let chosen = model.comparison.ids.contains(hit.id)
                    Button(chosen ? "移出对比" : "加入对比") { model.toggleComparison(hit.turn) }
                        .disabled(!chosen && model.comparison.ids.count >= 3)
                }
            }
        }
    }
}
