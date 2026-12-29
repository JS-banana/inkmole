import AppKit
import Observation
import WebKit

@MainActor @Observable
final class Workbench {
    enum Mode { case normal, offline, preview }
    enum Page: Equatable { case history, browser(Site), compare, rehearsal }

    let mode: Mode
    var page: Page = .history
    private(set) var visibilityID = UUID()
    private(set) var history = History([]) {
        didSet {
            comparison.reconcile(with: history)
            updateHits()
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
            if query.isEmpty && scope != .all { scope = .all }
            else { filterChanged() }
        }
    }
    var scope: SearchScope = .all { didSet { filterChanged() } }
    var source: Site? { didSet { filterChanged() } }
    var savedOnly = false { didSet { filterChanged() } }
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
        } else { refresh() }
    }

    /// Profiles are only exercised against an explicitly provided in-memory library.
    init(isolated library: AccountLibrary, beforePublication: (() async -> Void)? = nil) {
        mode = .preview
        location = { throw NSError(domain: "Preview storage disabled", code: 1) }
        accounts = library
        self.beforePublication = beforePublication
        library.onChange = { [weak self] change in self?.reload(change) }
        reload(.space)
    }

    private func reload(_ change: AccountLibrary.Change) {
        guard let accounts, !closed else { return }
        switch change {
        case .records: break
        case .authority(let site):
            redirect = nil
            problem = accounts.status(for: site)?.explanation
            trial.revoke(site)
            if page == .rehearsal { page = .history }
            return
        case .profile, .space:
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
        history = accounts.history
    }

    private func access() throws -> RecordStore {
        guard !closed, mode != .preview else { throw NSError(domain: "Preview storage disabled", code: 1) }
        if let store { return store }
        let result = try RecordStore(url: location())
        store = result
        return result
    }

    func refresh() {
        guard !closed, mode != .preview else { return }
        do {
            let turns = try access().list()
            if history.rows != turns { history = History(turns) }
            unreadable = false
            missingLibrary = false
        } catch {
            // An open handle pins its original file. Never offer to replace it if the path vanishes.
            missingLibrary = store == nil && (try? RecordStore.rootIsAbsent(at: location())) == true
            unreadable = !missingLibrary
            for browser in browsers.values { browser.configure(.off) }
            history = History([])
            select(nil)
            redirect = nil
            trial.reset()
        }
    }

    func createLibrary() {
        guard !closed, mode == .normal, missingLibrary, store == nil else { return }
        do { store = try RecordStore.createNewRoot(at: location()) }
        catch { problem = "未能新建资料库。请检查原位置和权限。" }
        refresh()
    }

    private func filterChanged() {
        select(nil)
        updateHits()
    }

    // Only the latest filter may publish results. No store or web view crosses
    // the actor boundary, only a value snapshot of already retained records.
    private func updateHits() {
        lookup?.cancel()
        requestID = UUID()
        guard !closed else { hits = []; searching = false; return }
        lookup = nil
        if history.rows.count <= 120 || (query.isEmpty && !savedOnly) {
            searching = false
            hits = history.hits(query, site: source, savedOnly: savedOnly, scope: scope)
            return
        }
        searching = true
        hits = []
        lookup = Task { [weak self, history, query, source, savedOnly, scope, requestID, beforePublication] in
            do { try await Task.sleep(for: .milliseconds(110)) } catch { return }
            let matches = await history.search(query, site: source, savedOnly: savedOnly, scope: scope)
            await beforePublication?()
            guard !Task.isCancelled, let self, self.requestID == requestID, !self.closed else { return }
            self.hits = matches
            self.searching = false
        }
    }

    func clearFilters() {
        query = ""
        source = nil
        scope = .all
        savedOnly = false
    }

    func library(search: Bool = false) {
        refresh()
        page = .history
        sidebarHidden = false
        shouldFocusSearch = search
    }

    func select(_ id: TurnReference?) {
        guard id == nil || history.rows.contains(where: { $0.reference == id }) else { return }
        returnedTurn = nil
        selected = id
    }

    enum CopyPart { case question, answer }

    func copy(_ part: CopyPart, of turn: LocalTurn, to clipboard: NSPasteboard = .general) -> Bool {
        guard !closed, history.contains(turn),
              let text = part == .question ? turn.prompt : turn.answer else { return false }
        clipboard.clearContents()
        return clipboard.setString(text, forType: .string)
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
        return (hits.firstIndex { $0.id == selected || ($0.term == nil && !savedOnly && $0.thread.id == selected.conversation) } ?? 0) + 1
    }

    func stepMatch(_ direction: Int) {
        guard page == .history, !query.isEmpty, let current = resultPosition, hits.count > 1 else { return }
        let index = (current - 1 + (direction < 0 ? -1 : 1) + hits.count) % hits.count
        select(hits[index].id)
    }

    func move(_ direction: Int) {
        let results = hits
        guard page == .history, !results.isEmpty else { return }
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

    func show(_ site: Site, conversation: String? = nil, confirmed: Bool = false) {
        guard !closed, mode == .normal else { return }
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
            }, didChange: { [weak self] in
                if self?.page == .history { self?.refresh() }
            })
        }
        page = .browser(site)
    }

    func open(_ id: ConversationKey) {
        guard id.origin == .unlinked, history.threads.contains(where: { $0.id == id }),
              let site = Site(rawValue: id.site) else { return }
        show(site, conversation: id.remote)
    }

    func close() {
        closed = true
        lookup?.cancel()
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
        for browser in browsers.values { browser.shutdown() }
        browsers.removeAll()
    }
}
