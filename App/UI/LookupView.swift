import SwiftUI

struct LookupLayout {
    let width: CGFloat
    var sideBySide: Bool { width >= 970 }
    var referenceWidth: CGFloat { sideBySide ? 320 : width }
    var websiteWidth: CGFloat { width - referenceWidth }
}

/// Handle Escape even after a result replaces the search field. A marked text
/// conversion or an attached sheet always gets its native cancellation first.
final class WorkspaceWindow: NSWindow {
    weak var workbench: Workbench?

    static func isComposing(_ responder: NSResponder?) -> Bool {
        (responder as? NSTextInputClient)?.hasMarkedText() == true
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53, attachedSheet == nil,
           workbench?.lookingUp == true, NSApp.keyWindow === self,
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           workbench?.escapeLookup(composing: Self.isComposing(firstResponder)) == true {
            return
        }
        if event.type == .keyDown, event.keyCode == 53, attachedSheet == nil, NSApp.keyWindow === self,
           let model = workbench, model.page == .history, model.recapReturn != nil,
           !Self.isComposing(firstResponder), !(firstResponder is NSTextView) {
            model.showRecap()
            return
        }
        if let model = workbench, model.page == .web, model.pair != nil, !model.lookingUp {
            switch event.type {
            case .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel:
                for tab in model.browsers.values where tab.view.window === self && !tab.view.isHidden {
                    let local = tab.view.convert(event.locationInWindow, from: nil)
                    if tab.view.bounds.contains(local) { model.interact(with: tab); break }
                }
            case .keyDown where !event.modifierFlags.contains(.command):
                if let responder = firstResponder as? NSView {
                    for tab in model.browsers.values where responder === tab.view || responder.isDescendant(of: tab.view) {
                        model.interact(with: tab)
                        break
                    }
                }
            default: break
            }
        }
        super.sendEvent(event)
    }
}

extension Workbench {
    var hasFilters: Bool { !query.isEmpty || scope != .all || source != nil || savedOnly }
    var numbered: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || scope != .all || savedOnly }
}

struct RecordList: View {
    @Bindable var model: Workbench
    let lookup: Bool
    var compactDates = false
    @Environment(\.ink) private var ink
    @FocusState private var focused: Bool

    var body: some View {
        let hits = model.hits
        let selection = model.resultPosition.map { hits[$0 - 1].id }
        VStack(spacing: 0) {
            search
            filters
            HStack {
                if model.searching || model.loadingHistory {
                    Text(model.loadingHistory ? "正在读取…" : "正在查找…")
                } else {
                    Text(model.numbered ? "\(hits.count) 条命中" : "\(hits.count) 段对话").monospacedDigit()
                }
                Spacer()
                if model.hasFilters {
                    Button("清除筛选") { model.clearFilters(); focused = true }
                        .buttonStyle(.plain).foregroundStyle(ink.accent)
                }
            }
            .font(.system(size: 12)).foregroundStyle(ink.secondary)
            .padding(.horizontal, 18).frame(height: 30)
            if lookup && hits.isEmpty {
                if !model.searching && !model.loadingHistory {
                    QuietState(icon: "magnifyingglass", heading: model.hasFilters ? "没有匹配的记录" : "还没有本机记录",
                               detail: model.hasFilters ? "试试其他词，或清除筛选。" : "已保存的文字会显示在这里。")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else { Spacer() }
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(hits) { hit in
                                ResultRow(model: model, hit: hit, selected: selection == hit.id && (!lookup || model.selected != nil),
                                          numbered: model.numbered, compactDates: compactDates,
                                          title: model.heading(for: hit.thread.id) ?? (model.numbered ? hit.turn.title : hit.thread.title)) {
                                    choose(hit.id)
                                }.id(hit.id)
                            }
                        }.padding(.horizontal, 10).padding(.bottom, 4)
                    }
                    .modifier(OverflowEdge(background: ink.sidebar))
                    .onChange(of: selection, initial: true) { _, id in if let id { scroll.scrollTo(id) } }
                    .onMoveCommand { direction in
                        if direction == .up || direction == .down { model.move(direction == .up ? -1 : 1) }
                    }
                }
            }
        }
        .onChange(of: model.shouldFocusSearch, initial: true) { _, requested in
            guard requested else { return }
            focused = true
            model.shouldFocusSearch = false
        }
    }

    private func choose(_ id: TurnReference) {
        if lookup { model.readHit(id) } else { model.select(id) }
        focused = false
    }

    private var search: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(ink.secondary)
            TextField("搜索本机记录", text: $model.query).textFieldStyle(.plain)
                .focused($focused)
                .onSubmit {
                    if let index = model.resultPosition { choose(model.hits[index - 1].id) }
                }
                .onMoveCommand { direction in
                    guard !WorkspaceWindow.isComposing(NSApp.keyWindow?.firstResponder) else { return }
                    if direction == .up || direction == .down { model.move(direction == .up ? -1 : 1) }
                }
                .onExitCommand {
                    // The owning window dispatches reference Escape before this field.
                    if !lookup { model.query = ""; focused = false }
                }
            if !model.query.isEmpty {
                GlyphButton(symbol: "xmark.circle.fill", title: "清空搜索") { model.query = ""; focused = true }
            } else {
                Text("⇧⌘K").font(.system(size: 11, design: .rounded)).foregroundStyle(ink.secondary).accessibilityHidden(true)
            }
        }
        .padding(.leading, 10).padding(.trailing, model.query.isEmpty ? 10 : 2)
        .frame(height: 34)
        .background(ink.paper, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(focused ? ink.accent : ink.line, lineWidth: focused ? 2 : 1))
        .padding(.horizontal, 14)
    }

    private var filters: some View {
        HStack(spacing: 5) {
            Menu {
                Button("全部站点") { model.source = nil }
                ForEach(Site.allCases, id: \.self) { site in
                    Button(site.rawValue) { model.source = site }
                }
            } label: { Text(model.source?.rawValue ?? "全部站点") }
            .help("仅筛选本机记录，不切换网页")
            Menu {
                ForEach(SearchScope.allCases, id: \.self) { scope in
                    Button(scope.rawValue) { model.scope = scope }
                }
            } label: { Text(model.scope.rawValue) }.help("筛选消息角色")
            Spacer(minLength: 0)
            Button { model.savedOnly.toggle() } label: {
                Image(systemName: model.savedOnly ? "bookmark.fill" : "bookmark")
                    .foregroundStyle(model.savedOnly ? ink.bookmark : ink.secondary)
                    .frame(width: 27, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("只看精选")
            .accessibilityLabel("只看精选").accessibilityAddTraits(model.savedOnly ? .isSelected : [])
        }
        .menuStyle(.borderlessButton).font(.system(size: 12))
        .padding(.horizontal, 14).padding(.top, 7)
    }
}

struct LookupView: View {
    let model: Workbench
    let compact: Bool
    @Environment(\.ink) private var ink

    private var match: LocalTurn? { model.lookupTurn.flatMap { model.history.turn($0) } }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.unreadable || model.missingLibrary {
                VStack(spacing: 10) {
                    QuietState(icon: "externaldrive.badge.exclamationmark", heading: "暂时无法查找",
                               detail: "请在本机记录中检查原资料库。")
                    Button("打开本机记录") { model.library() }.buttonStyle(ActionStyle())
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ZStack {
                    RecordList(model: model, lookup: true)
                        .padding(.top, 12).frame(maxWidth: compact ? 650 : .infinity)
                        .opacity(match == nil ? 1 : 0)
                        .allowsHitTesting(match == nil).accessibilityHidden(match != nil).disabled(match != nil)
                    if let match, let thread = model.history.thread(match.key) {
                        ReaderView(model: model, thread: thread, focus: match.reference, reference: true)
                            .id(thread.id).background(ink.paper)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(ink.sidebar)
            }
            Divider()
            HStack(spacing: 5) {
                Label("仅本机查看，未带入网页", systemImage: "lock")
                if !compact, let site = model.currentSite {
                    Spacer(minLength: 2)
                    Button { model.escapeLookup(composing: false) } label: {
                        Label("回到 " + site.rawValue, systemImage: "chevron.left")
                            .frame(minHeight: 30).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            .font(.system(size: 12)).foregroundStyle(ink.accent).lineLimit(1)
            .frame(height: 44).padding(.horizontal, 14)
        }
        .background(ink.chrome)
        .overlay(alignment: .leading) { if !compact { Rectangle().fill(ink.line).frame(width: 1) } }
    }

    private var header: some View {
        HStack(spacing: 7) {
            if let match {
                Button { model.backToHits() } label: {
                    Label("结果", systemImage: "chevron.left").frame(minHeight: 30).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Spacer(minLength: 2)
                HStack(spacing: 4) {
                    SiteLabel(name: match.site, size: 13)
                    Text("· 第 \(model.history.position(of: match) ?? 1) 轮").fontWeight(.medium)
                }.accessibilityElement(children: .combine)
            } else {
                Text("搜本机").font(.system(size: 14, weight: .semibold))
            }
            Spacer(minLength: 2)
            GlyphButton(symbol: "book", title: "在本机记录中查看") { model.library() }
            GlyphButton(symbol: "xmark", title: "关闭查找，返回草稿 Esc") { model.escapeLookup(composing: false) }
        }
        .lineLimit(1).padding(.horizontal, 12).frame(height: 48)
    }
}
