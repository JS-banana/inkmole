import AppKit
import Observation
import WebKit

@MainActor @Observable
final class Workbench {
    enum Mode { case normal, offline, preview }
    enum Page: Equatable { case start, web, history, recap, compare, rehearsal }

    let mode: Mode
    let recap = Recap()
    var editNote: Recap.Edit?
    var requestRemoval: RemovalRequest?
    var exportRequest: ExportRequest?
    var showingTrash = false
    private(set) var trashItems: [TrashItem] = []
    @ObservationIgnored private var changingVisibility = false
    var recapReturn: TurnReference?
    var recapAnchor: TurnReference?
    var page: Page = .history {
        didSet {
            if page != .web { lookingUp = false; lookupTurn = nil; lookupOrigin = nil; choosingPartner = false }
            if page != .history { recapReturn = nil }
            if page != .recap { editNote = nil }
            if page != .history && !lookingUp { shouldFocusSearch = false }
        }
    }
    private(set) var lookingUp = false
    private(set) var lookupTurn: TurnReference?
    var searchingLocal: Bool { page == .history || lookingUp }
    private(set) var loadingHistory = false
    @ObservationIgnored private var feed: HistoryFeed?
    var currentSite: Site?
    private(set) var pair: WebsitePair?
    private(set) var lookupOrigin: Site?
    var choosingPartner = false
    let recording = RecordingCenter()
    var showingSettings = false
    var editRule: RecordingRule.Edit?
    @ObservationIgnored private var exampleTitles: [ConversationKey: String] = [:]
    @ObservationIgnored private var profileNames: [Site: String] = [:]
    var hasWebsites: Bool { mode == .normal || samplePage != nil }
    var navigationBlocked: Bool {
        closed || (accounts != nil && !recap.available) || showingSettings || editRule != nil ||
        editNote != nil || exportRequest != nil || showingTrash || requestRemoval != nil ||
        choosingPartner || redirect != nil || problem != nil
    }

    var currentTab: BrowserTab? { currentSite.flatMap { browsers[$0] } }
    @ObservationIgnored private var samplePage: ((Site) throws -> BrowserTab)?
    private(set) var visibilityID = UUID()
    @ObservationIgnored private var incremental = false
    @ObservationIgnored private var changingFilters = false
    private(set) var history = History([]) {
        didSet {
            comparison.reconcile(with: history, removing: changingVisibility)
            if let recapReturn, history.turn(recapReturn) == nil { self.recapReturn = nil }
            if let selected, history.turn(selected) == nil { select(nil) }
            if let lookupTurn, history.turn(lookupTurn) == nil { self.lookupTurn = nil }
            updateHits(retainingMatches: incremental)
        }
    }
    private(set) var hits: [HistoryHit] = []
    private(set) var searching = false
    @ObservationIgnored private var lookup: Task<Void, Never>?
    @ObservationIgnored private var requestID = UUID()
    @ObservationIgnored private var accounts: AccountLibrary?
    @ObservationIgnored private var beforePublication: (() async -> Void)?
    @ObservationIgnored private var closed = false
    var query = "" {
        didSet {
            guard query != oldValue else { return }
            filterChanged()
        }
    }
    var scope: SearchScope = .all { didSet { if oldValue != scope { filterChanged() } } }
    var source: Site? { didSet { if oldValue != source { filterChanged() } } }
    var savedOnly = false { didSet { if oldValue != savedOnly { filterChanged() } } }
    private(set) var selected: TurnReference?
    var shouldFocusSearch = false
    var sidebarHidden = false
    private(set) var returnedTurn: TurnReference?
    private(set) var comparison = Comparison()
    let trial = Rehearsal()
    var problem: String?
    var unreadable = false
    private(set) var missingLibrary = false
    var redirect: ConversationKey?
    private(set) var browsers: [Site: BrowserTab] = [:]
    @ObservationIgnored private var store: RecordStore?
    @ObservationIgnored private let location: () throws -> URL

    init(mode: Mode, sample: [LocalTurn] = [], location: @escaping () throws -> URL = { try RecordStore.location }) {
        self.mode = mode
        self.location = location
        if mode == .preview {
            history = History(sample)
            updateHits()
        } else {
            if mode == .normal { page = .start }
            refresh()
        }
    }

    /// Profiles are only exercised against an explicitly provided in-memory library.
    init(isolated library: AccountLibrary, profileNames: [Site: String] = [:],
         exampleTitles: [ConversationKey: String] = [:], samplePage: ((Site) throws -> BrowserTab)? = nil,
         beforePublication: (() async -> Void)? = nil) {
        mode = .preview
        location = { throw NSError(domain: "Preview storage disabled", code: 1) }
        accounts = library
        self.profileNames = profileNames
        self.beforePublication = beforePublication
        library.onChange = { [weak self] change in self?.reload(change) }
        reload(.space)
        self.exampleTitles = exampleTitles
        self.samplePage = samplePage
        if samplePage != nil { page = .start }
    }

    func heading(for key: ConversationKey) -> String? {
        guard !closed, history.thread(key) != nil else { return nil }
        return exampleTitles[key]
    }

    private func reload(_ change: AccountLibrary.Change) {
        guard let accounts, !closed else { return }
        // Any scope, policy, visibility or content change requires a new full preview.
        exportRequest = nil
        switch change {
        case .records: break
        case .visibility(let key):
            changingVisibility = true
            requestRemoval = nil
            redirect = nil
            if let site = Site(rawValue: key.site) { browsers[site]?.visibilityChanged(key) }
            if recapAnchor?.conversation == key { recapAnchor = nil }
            if recapReturn?.conversation == key { recapReturn = nil }
        case .authority(let site):
            trashItems = accounts.trashItems
            if let tab = browsers[site] {
                if tab.changingPolicy { return }
                if !tab.isAvailable {
                    recording[site].interrupt(.identity)
                    tab.closePopups()
                    if editRule?.site == site { editRule = nil }
                }
            }
            redirect = nil
            problem = accounts.status(for: site)?.explanation
            trial.revoke(site)
            if page == .rehearsal { page = .history }
            return
        case .profile, .space:
            let next = Site.allCases.compactMap { accounts.selected($0) }
            if case .space = change { recap.select(next, resetting: true) }
            else { recap.select(next, resetting: false) }
            showingTrash = false
            requestRemoval = nil
            editNote = nil
            recapReturn = nil
            recapAnchor = nil
            if case let .profile(site) = change {
                if pair?.sites.contains(site) == true { pair = nil }
                browsers.removeValue(forKey: site)?.shutdown()
                if currentSite == site { currentSite = nil }
            } else {
                closeBrowsers()
                exampleTitles.removeAll()
                recording.close()
            }
            for site in Site.allCases {
                if case let .profile(changed) = change, changed != site { continue }
                recording.bind(site, to: accounts.selected(site), name: profileNames[site] ?? "合成档案")
            }
            showingSettings = false
            editRule = nil
            visibilityID = UUID()
            lookup?.cancel()
            selected = nil
            returnedTurn = nil
            redirect = nil
            problem = nil
            shouldFocusSearch = false
            sidebarHidden = false
            page = .history
            if case let .profile(site) = change {
                trial.revoke(site)
            } else {
                trial.restrict(to: Site.allCases.filter { accounts.selected($0) != nil })
                history = History([])
                clearFilters()
            }
        }
        if case .records = change { incremental = true }
        history = accounts.history
        trashItems = accounts.trashItems
        changingVisibility = false
        incremental = false
    }

    private func access() throws -> RecordStore {
        guard !closed, mode != .preview else { throw NSError(domain: "Preview storage disabled", code: 1) }
        if let store { return store }
        let result = try RecordStore(url: location())
        connect(result)
        return result
    }

    private func connect(_ store: RecordStore) {
        self.store = store
        let source = HistoryFeed(store: store)
        feed = source
        source.onUpdate = { [weak self] update in
            guard let self, !self.closed else { return }
            switch update {
            case .loading:
                self.loadingHistory = true
                self.unreadable = false
                self.missingLibrary = false
                self.recording.setAvailable(false)
                self.history = History([])
            case .ready(let next):
                self.incremental = !self.loadingHistory && !self.history.rows.isEmpty
                self.history = next
                self.incremental = false
                self.loadingHistory = false
                self.unreadable = false
                self.missingLibrary = false
                self.recording.setAvailable(true)
            case .unavailable: self.withdrawHistory()
            }
        }
    }

    private func withdrawHistory() {
        // Never offer to replace a previously opened file if the path vanishes.
        loadingHistory = false
        missingLibrary = store == nil && (try? RecordStore.rootIsAbsent(at: location())) == true
        unreadable = !missingLibrary
        recording.setAvailable(false)
        history = History([])
        select(nil)
        redirect = nil
        trial.reset()
    }

    func refresh() {
        guard !closed, mode != .preview else { return }
        do {
            _ = try access()
            try feed?.refresh()
        } catch { if !unreadable { withdrawHistory() } }
    }

    func createLibrary() {
        guard !closed, mode == .normal, missingLibrary, store == nil else { return }
        do { connect(try RecordStore.createNewRoot(at: location())) }
        catch { problem = "未能新建资料库。请检查原位置和权限。" }
        refresh()
    }

    private func filterChanged() {
        guard !changingFilters else { return }
        lookupTurn = nil
        select(nil)
        updateHits()
    }

    // Only the latest filter may publish results. No store or web view crosses
    // the actor boundary, only a value snapshot of already retained records.
    private func updateHits(retainingMatches: Bool = false) {
        lookup?.cancel()
        requestID = UUID()
        guard !closed else { hits = []; searching = false; return }
        lookup = nil
        if retainingMatches && page == .history && selected == nil, let first = hits.first,
           history.turn(first.id) != nil { selected = first.id }
        let small = history.rows.count <= 120 && !history.rows.contains { ($0.answer?.utf8.count ?? 0) > 32_000 || $0.prompt.utf8.count > 32_000 }
        if small || (query.isEmpty && !savedOnly && scope == .all) {
            searching = false
            hits = history.hits(query, site: source, savedOnly: savedOnly, scope: scope)
            return
        }
        if !retainingMatches || hits.isEmpty {
            searching = true
            hits = []
        }
        lookup = Task { [weak self, history, query, source, savedOnly, scope, requestID, beforePublication] in
            if !query.isEmpty && !retainingMatches {
                do { try await Task.sleep(for: .milliseconds(110)) } catch { return }
            }
            let matches = await history.search(query, site: source, savedOnly: savedOnly, scope: scope)
            await beforePublication?()
            guard !Task.isCancelled, let self, self.requestID == requestID, !self.closed else { return }
            // Revalidate the file and external commits after suspension. An invalidated
            // feed withdraws history synchronously and changes this request's generation.
            do { try self.feed?.refresh() } catch { return }
            guard self.requestID == requestID else { return }
            self.hits = matches
            self.searching = false
        }
    }

    func clearFilters() {
        changingFilters = true
        query = ""
        source = nil
        scope = .all
        savedOnly = false
        changingFilters = false
        filterChanged()
    }

    func search() {
        guard !closed else { return }
        guard page == .web, let tab = currentTab else { library(search: true); return }
        refresh()
        tab.rememberResponder()
        lookupOrigin = tab.site
        lookupTurn = nil
        lookingUp = true
        shouldFocusSearch = true
    }

    func readHit(_ id: TurnReference) {
        guard lookingUp, hits.contains(where: { $0.id == id }), history.turn(id) != nil else { return }
        select(id)
        shouldFocusSearch = false
        lookupTurn = id
    }

    func backToHits() {
        guard lookingUp else { return }
        lookupTurn = nil
        shouldFocusSearch = true
    }

    @discardableResult
    func escapeLookup(composing: Bool) -> Bool {
        guard !composing, lookingUp, page == .web, !showingSettings, editRule == nil else { return false }
        lookingUp = false
        lookupTurn = nil
        if let lookupOrigin, browsers[lookupOrigin] != nil { currentSite = lookupOrigin }
        lookupOrigin = nil
        shouldFocusSearch = false
        if let tab = currentTab {
            Task { @MainActor [weak self, weak tab] in
                guard let self, let tab, !self.closed, self.currentTab === tab, self.page == .web, !self.lookingUp,
                      let window = tab.view.window, window.isKeyWindow, window.attachedSheet == nil else { return }
                window.makeFirstResponder(tab.lastResponder ?? tab.view)
            }
        }
        return true
    }

    func library(search: Bool = false) {
        guard !closed else { return }
        refresh()
        page = .history
        sidebarHidden = false
        shouldFocusSearch = search
    }

    func select(_ id: TurnReference?) {
        if let id, history.turn(id) == nil { return }
        returnedTurn = nil
        selected = id
        if id != recapReturn { recapReturn = nil }
    }

    enum CopyPart { case question, answer }

    func copy(_ part: CopyPart, of turn: LocalTurn, to clipboard: NSPasteboard = .general) -> Bool {
        guard !closed, history.contains(turn),
              let text = part == .question ? turn.prompt : turn.answer else { return false }
        clipboard.clearContents()
        return clipboard.setString(text, forType: .string)
    }

    var canManageSamples: Bool { !closed && mode == .preview && accounts != nil && recap.available }

    var exportSites: [Site] { Site.allCases.filter { accounts?.selected($0) != nil } }

    func trashLabel(_ item: TrashItem) -> String {
        guard canManageSamples, trashItems.contains(where: { $0.id == item.id }) else { return "" }
        switch item.target {
        case .answer(let id): return history.turn(id)?.title ?? "示例回答"
        case .conversation(let key): return exampleTitles[key] ?? key.site + " 示例会话"
        }
    }

    func beginExport(_ current: ConversationKey?) {
        guard canManageSamples, let accounts, !history.rows.isEmpty else { return }
        if let current, history.thread(current) == nil { return }
        let focused = resultPosition.map { hits[$0 - 1].thread.id }
        exportRequest = ExportRequest(current: current ?? focused, initial: current.map(ExportTarget.conversation) ?? .visible,
                                      revision: accounts.revision)
    }

    func exportPreview(_ choice: ExportChoice, for request: ExportRequest) throws -> SampleExport? {
        guard canManageSamples, let accounts, exportRequest?.id == request.id,
              request.revision == accounts.revision else { throw AccountLibrary.Failure.stale }
        return try accounts.preview(choice)
    }

    func verifyExport(_ document: SampleExport, for request: ExportRequest) throws -> Int {
        guard canManageSamples, let accounts, exportRequest?.id == request.id,
              request.revision == accounts.revision else { throw AccountLibrary.Failure.stale }
        let run = try SampleExportDirectory()
        defer { run.close() }
        let location = try run.publish(document, from: accounts)
        let data = try Data(contentsOf: location)
        guard data == Data(document.text.utf8) else { throw SampleExportDirectory.Failure.mismatch }
        guard run.close() else { throw SampleExportDirectory.Failure.io }
        return data.count
    }

    func chooseSample(_ turn: LocalTurn) {
        guard canManageSamples else { return }
        comparison.chooseSample(turn, in: history)
    }

    func askRemoval(_ target: RemovalTarget) {
        guard canManageSamples else { return }
        requestRemoval = accounts?.requestRemoval(target)
    }

    func confirmRemoval(_ request: RemovalRequest) {
        guard canManageSamples, let accounts else { return }
        requestRemoval = nil
        do { try accounts.moveToTrash(request) }
        catch { problem = "记录或权限已变化，请重新查看后再移除。" }
    }

    func restore(_ item: TrashItem) {
        guard canManageSamples, let accounts else { return }
        do { try accounts.restore(item) }
        catch { problem = "当前资料范围已变化。请重新打开废纸篓。" }
    }

    func toggleComparison(_ turn: LocalTurn) {
        guard history.contains(turn) else { return }
        comparison.toggle(turn)
    }

    func focus(_ turn: LocalTurn) {
        guard history.contains(turn) else { return }
        clearFilters()
        selected = turn.reference
        returnedTurn = turn.reference
        library()
    }

    var resultPosition: Int? {
        guard !hits.isEmpty else { return nil }
        guard let selected else { return 1 }
        return (hits.firstIndex { $0.id == selected || ($0.term == nil && !savedOnly && scope == .all && $0.thread.id == selected.conversation) } ?? 0) + 1
    }

    func stepMatch(_ direction: Int) {
        guard searchingLocal, !query.isEmpty, let current = resultPosition, hits.count > 1 else { return }
        let index = (current - 1 + (direction < 0 ? -1 : 1) + hits.count) % hits.count
        if lookupTurn != nil { readHit(hits[index].id) } else { select(hits[index].id) }
    }

    func move(_ direction: Int) {
        let results = hits
        guard searchingLocal, !results.isEmpty else { return }
        guard let current = resultPosition else { return }
        select(results[min(max(0, current - 1 + direction), results.count - 1)].id)
    }

    func keep(_ turn: LocalTurn) { mark(turn, kept: true) }
    func unmark(_ turn: LocalTurn) { mark(turn, kept: false) }

    private func mark(_ turn: LocalTurn, kept: Bool) {
        guard turn.state == (kept ? "complete" : "kept"), turn.answer != nil, history.contains(turn) else { return }
        if let accounts {
            do { try accounts.mark(turn, kept: kept) }
            catch { problem = "记录或资料范围已变化。请重新选择。" }
            return
        }
        if mode == .preview {
            history = History(history.rows.map { row in
                row.reference == turn.reference ? row.updating(answer: turn.answer, state: kept ? "kept" : "complete") : row
            })
            return
        }
        do {
            if kept { _ = try access().keep(turn) } else { try access().unmark(turn) }
            refresh()
        } catch { problem = kept ? "没有写入精选。请刷新记录后重试。" : "未能取消精选。请刷新记录后重试。" }
    }

    /// Explicit selection only. Sample pages have no route to Site.open or the development library.
    func visit(_ site: Site) {
        guard !closed else { return }
        if mode == .normal { show(site); return }
        guard mode == .preview, let samplePage, let accounts, let owner = accounts.selected(site) else { return }
        if browsers[site] == nil {
            do {
                let tab = try samplePage(site)
                guard let sample = tab.sample, sample.library === accounts,
                      sample.context.owner == owner, accounts.isCurrent(sample.context),
                      !tab.view.configuration.websiteDataStore.isPersistent else {
                    tab.shutdown()
                    throw AccountLibrary.Failure.invalidProfile
                }
                browsers[site] = tab
                recording[site].attach(tab)
            } catch { problem = "未能打开隔离示例。请重新打开预览。"; return }
        }
        selectWebsite(site)
    }

    private func selectWebsite(_ site: Site) {
        if let pair, !pair.sites.contains(site) { self.pair = nil }
        if lookingUp { lookupOrigin = site }
        currentSite = site
        page = .web
    }

    /// The pair stores column order. The interaction target never supplies capture identity.
    func canTogglePair(width: CGFloat) -> Bool {
        page == .web && currentTab != nil && (pair != nil || (!lookingUp && width >= WebsitePair.minimumWidth))
    }

    func togglePair(width: CGFloat) {
        guard canTogglePair(width: width) else { return }
        if pair != nil { endPair() }
        else { choosingPartner = true }
    }

    func beginPair(with site: Site) {
        guard page == .web, !lookingUp, pair == nil, let first = currentTab, first.site != site else { return }
        first.rememberResponder()
        visit(site)
        guard currentTab?.site == site, browsers[first.site] === first else { return }
        pair = WebsitePair(left: first.site, right: site)
        currentSite = first.site
        choosingPartner = false
    }

    func endPair() {
        guard !closed else { return }
        pair = nil
        choosingPartner = false
    }

    func interact(with tab: BrowserTab) {
        guard !closed, page == .web, !lookingUp, pair?.sites.contains(tab.site) == true,
              browsers[tab.site] === tab, !tab.view.isHidden else { return }
        if currentSite != tab.site { currentTab?.rememberResponder(); currentSite = tab.site }
    }

    func displayedSites(width: CGFloat) -> [Site] {
        guard page == .web, let tab = currentTab else { return [] }
        if lookingUp { return LookupLayout(width: width).sideBySide ? [tab.site] : [] }
        if let pair, width >= WebsitePair.minimumWidth { return pair.sites }
        return [tab.site]
    }

    func switchWebsite(_ site: Site, width: CGFloat) {
        if lookingUp && !LookupLayout(width: width).sideBySide { escapeLookup(composing: false) }
        currentTab?.rememberResponder()
        visit(site)
        if !lookingUp, let tab = browsers[site], tab === currentTab {
            Task { @MainActor [weak self, weak tab] in
                guard let self, let tab, self.page == .web, !self.lookingUp, self.currentTab === tab,
                      !tab.view.isHidden, let window = tab.view.window, window.isKeyWindow,
                      let responder = tab.lastResponder, responder.window === window,
                      window.firstResponder !== responder, window.attachedSheet == nil else { return }
                window.makeFirstResponder(responder)
            }
        }
    }

    func backToChat() {
        guard !closed, hasWebsites else { return }
        if lookingUp { escapeLookup(composing: false); return }
        page = currentTab == nil ? .start : .web
    }

    func show(_ site: Site, conversation: String? = nil, confirmed: Bool = false) {
        guard !closed, mode == .normal else { return }
        if let conversation, history.thread(ConversationKey(site: site.rawValue, remote: conversation)) == nil { return }
        let url = conversation.flatMap { site.conversationURL($0) }
        if conversation != nil && url == nil { problem = "没有可验证的官网会话地址。"; return }
        if let browser = browsers[site] {
            if let url, browser.view.url != url {
                guard confirmed else {
                    redirect = ConversationKey(site: site.rawValue, remote: url.lastPathComponent)
                    return
                }
                browser.view.load(URLRequest(url: url))
            }
        } else {
            browsers[site] = BrowserTab(site: site, destination: url, openStore: { [weak self] in
                guard let self else { throw NSError(domain: "Closed", code: 1) }
                return try self.access()
            })
            if let tab = browsers[site] { recording[site].attach(tab) }
        }
        selectWebsite(site)
    }

    func confirmRedirect(_ id: ConversationKey) {
        guard redirect == id, id.origin == .unlinked,
              history.thread(id) != nil, let site = Site(rawValue: id.site) else { return }
        redirect = nil
        show(site, conversation: id.remote, confirmed: true)
    }

    func open(_ id: ConversationKey) {
        guard id.origin == .unlinked, history.thread(id) != nil,
              let site = Site(rawValue: id.site) else { return }
        show(site, conversation: id.remote)
    }

    func close() {
        closed = true
        exportRequest = nil
        requestRemoval = nil
        showingTrash = false
        trashItems = []
        recap.select([], resetting: true)
        editNote = nil
        recapAnchor = nil
        recapReturn = nil
        feed?.close()
        feed = nil
        store = nil
        lookingUp = false
        lookupTurn = nil
        lookup?.cancel()
        showingSettings = false
        editRule = nil
        recording.close()
        samplePage = nil
        exampleTitles.removeAll()
        accounts?.onChange = nil
        accounts?.lock()
        accounts = nil
        history = History([])
        clearFilters()
        selected = nil
        returnedTurn = nil
        redirect = nil
        problem = nil
        trial.reset()
        closeBrowsers()
    }

    private func closeBrowsers() {
        pair = nil
        lookupOrigin = nil
        choosingPartner = false
        currentSite = nil
        for browser in browsers.values { browser.shutdown() }
        browsers.removeAll()
    }
}


struct WebsitePair: Equatable {
    static let minimumWidth: CGFloat = 1_080
    let left: Site
    let right: Site
    var sites: [Site] { [left, right] }

    func other(than site: Site?) -> Site { site == right ? left : right }
}
