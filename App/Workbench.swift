import AppKit
import Observation
import WebKit

@MainActor @Observable
final class Workbench {
    enum Mode { case normal, offline, preview }
    enum Page: Equatable { case history, browser(Site), compare, rehearsal }

    let mode: Mode
    var page: Page = .history
    var history = History([])
    var query = "" { didSet { if query != oldValue { selected = nil } } }
    var scope: SearchScope = .all { didSet { selected = nil } }
    var source: Site? { didSet { selected = nil } }
    var savedOnly = false { didSet { selected = nil } }
    var selected: String?
    var searchPulse = 0
    var comparison = Comparison()
    let trial = Rehearsal()
    var problem: String?
    var unreadable = false
    var redirect: ConversationKey?
    private(set) var browsers: [Site: BrowserTab] = [:]
    @ObservationIgnored private var store: RecordStore?

    init(mode: Mode, sample: [LocalTurn] = []) {
        self.mode = mode
        if mode == .preview { history = History(sample) }
        else { refresh() }
    }

    private func access() throws -> RecordStore {
        guard mode != .preview else { throw NSError(domain: "Preview storage disabled", code: 1) }
        if let store { return store }
        let result = try RecordStore(url: RecordStore.location)
        store = result
        return result
    }

    func refresh() {
        guard mode != .preview else { return }
        do {
            let root = try RecordStore.location.deletingLastPathComponent()
            let exists = FileManager.default.fileExists(atPath: root.path)
            let turns = try exists || store != nil ? access().list() : []
            if history.rows != turns { history = History(turns) }
            unreadable = false
        } catch { unreadable = true }
    }

    var hits: [HistoryHit] {
        history.hits(query, site: source, savedOnly: savedOnly, scope: scope)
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
        if search { searchPulse += 1 }
    }

    func focus(_ turn: LocalTurn) {
        clearFilters()
        selected = turn.id
        library()
    }

    func move(_ direction: Int) {
        let results = hits
        guard page == .history, !results.isEmpty else { return }
        let i = results.firstIndex { $0.id == selected }
            ?? results.firstIndex { $0.thread.turns.contains { $0.id == selected } } ?? 0
        selected = results[min(max(0, i + direction), results.count - 1)].id
    }

    func keep(_ turn: LocalTurn) {
        guard turn.state == "complete" else { return }
        if mode == .preview {
            history = History(history.rows.map { row in
                row.id == turn.id ? LocalTurn(id: row.id, site: row.site, conversation: row.conversation,
                                               prompt: row.prompt, answer: row.answer, state: "kept") : row
            })
            return
        }
        do {
            _ = try access().keep(turn)
            refresh()
        } catch { problem = "没有写入精选。请刷新记录后重试。" }
    }

    func unmark(_ turn: LocalTurn) {
        guard turn.state == "kept" else { return }
        if mode == .preview {
            history = History(history.rows.map { row in
                row.id == turn.id ? LocalTurn(id: row.id, site: row.site, conversation: row.conversation,
                                               prompt: row.prompt, answer: row.answer, state: "complete") : row
            })
            return
        }
        do {
            try access().unmark(turn)
            refresh()
        } catch { problem = "未能取消精选。请刷新记录后重试。" }
    }

    func show(_ site: Site, conversation: String? = nil, confirmed: Bool = false) {
        guard mode == .normal else { return }
        let url = conversation.flatMap(site.conversationURL)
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
        guard let site = Site(rawValue: id.site) else { return }
        show(site, conversation: id.remote)
    }

    func close() {
        trial.reset()
        for browser in browsers.values { browser.shutdown() }
        browsers.removeAll()
    }
}
