import Foundation
import WebKit

nonisolated enum Retention: String, CaseIterable, Sendable {
    case off = "不保存"
    case questions = "只存提问"
    case curated = "提问与精选"
    case full = "问答文字"

    var description: String {
        switch self {
        case .off: "不记录新的提问或回答。"
        case .questions: "只保留已发送的提问，不读取回答正文。"
        case .curated: "自动保存提问。最新完整回答可在下一次发送或离开会话前手动精选。"
        case .full: "保留之后的提问和能确认的回答文字，不含图片或附件。"
        }
    }
}

/// Only the native recorder can issue this after validating the current DOM and saved bytes.
struct ConfirmedSelection {
    let turn: LocalTurn
    fileprivate init(_ turn: LocalTurn) { self.turn = turn }
}

// Owned by one enabled web view; no state is taken from the selected tab.
@MainActor
final class LiveRecorder {
    let retention: Retention
    private var token = UUID().uuidString
    private let site: Site
    private let rules: SiteRules
    private let script: String
    private enum Destination {
        case development(RecordStore)
        case isolated(AccountPage)

        var origin: RecordOrigin {
            if case let .isolated(page) = self { return page.context.conversation.origin }
            return .unlinked
        }

        func allows(_ view: WKWebView, fixture: String?) -> Bool {
            if case let .isolated(page) = self { return page.allows(view, fixture: fixture) }
            return true
        }
    }
    private let destination: Destination
    private var receipts: [String: AccountLibrary.Submission] = [:]
    private var pollRevision: UInt64 = 0
    private var documentRevision = 0
    private var stopped = false
    private weak var boundView: WKWebView?
    private var hasBoundView = false
    private var last: LocalTurn?
    private var previous: LocalTurn?
    private var sourcePath: String?
    private(set) var generating = false
    private(set) var needsAttention = false
    private(set) var awakened = false

    /// A receipt carries no text. A complete curated candidate is still just a saved question.
    enum Receipt: String {
        case question = "上轮仅保存了提问"
        case fragment = "上轮保留了部分回答"
        case complete = "上轮问答文字已保存"
        case kept = "上轮回答已精选"
    }

    var receipt: Receipt? {
        guard let last else { return nil }
        if last.state == "kept" { return .kept }
        guard retention == .full else { return .question }
        switch last.state {
        case "complete": return .complete
        case "partial": return .fragment
        default: return .question
        }
    }

    init(site: Site, rules: SiteRules, store: RecordStore, retention: Retention = .full) throws {
        guard retention != .off else { throw Failure.invalidEvent }
        self.retention = retention
        self.site = site
        self.rules = rules
        self.destination = .development(store)
        self.script = try pageScript("Live")
    }

    init(page: AccountPage, rules: SiteRules) throws {
        site = page.context.owner.site
        retention = page.context.policy
        self.rules = rules
        destination = .isolated(page)
        script = try pageScript("Live")
        try page.library.observe(page.context) { [weak self] in self?.stop() }
    }

    private func persist(_ turn: LocalTurn) throws {
        switch destination {
        case let .development(store):
            try store.save(turn)
        case let .isolated(page):
            guard turn.key == page.context.conversation, let id = UUID(uuidString: turn.id) else {
                throw Failure.invalidEvent
            }
            if let answer = turn.answer {
                guard let ticket = receipts[turn.id] else { throw Failure.invalidEvent }
                try page.library.receive(answer, complete: turn.finished, revision: pollRevision, for: ticket)
            } else {
                let ticket = try page.library.submit(turn.prompt, eventID: UUID(), on: page.context, localID: id)
                receipts = receipts.filter { $0.key == last?.id }
                receipts[turn.id] = ticket
            }
        }
    }

    private struct Event: Decodable {
        struct Completion: Decodable { let id, answer: String }
        let prior: Completion?
        let status: String
        let notice: String?
        let id, conversation, prompt, answer: String?
        let complete, generating, awakened: Bool?
    }

    func selectable(at url: URL?) -> LocalTurn? {
        guard !stopped, retention == .curated, let last, last.state == "complete",
              let url, site.permits(url), sourcePath == nil || sourcePath == url.path,
              last.conversation == url.lastPathComponent else { return nil }
        if case let .isolated(page) = destination {
            guard page.library.isCurrent(page.context), page.library.destination(last.key, on: page.context) == url else { return nil }
        }
        return last
    }

    func invalidateSelection() {
        documentRevision += 1
        if let boundView { removeListener(from: boundView) }
        token = UUID().uuidString
        sourcePath = nil
        generating = false
        needsAttention = false
        last = nil
        previous = nil
        receipts.removeAll()
    }

    // Revalidate in the current isolated world. Only the ID is sent to WebKit;
    // cached answer text stays on the native side until the exact check passes.
    func keep(id: String, in view: WKWebView, fixture: String? = nil) async throws {
        guard !stopped, boundView === view, destination.allows(view, fixture: fixture),
              retention == .curated, let saved = last, saved.id == id, saved.state == "complete",
              let expected = saved.answer, let url = view.url, !view.isLoading,
              let host = site.url.host else { throw Failure.invalidEvent }
        let local = fixture != nil && url.absoluteString == "about:blank"
        guard local || (fixture == nil && site.permits(url) && sourcePath == url.path),
              saved.conversation == (fixture ?? url.lastPathComponent)
        else { throw Failure.invalidEvent }

        let revision = documentRevision
        let arguments: [String: Any] = [
            "token": token, "id": id, "origin": "https://\(host)", "path": url.path, "fixture": local,
            "site": site.rawValue, "rules": rules.fields, "conversation": saved.conversation
        ]
        let value = try await view.callAsyncJavaScript(pageScript("Select"), arguments: arguments,
                                                       in: nil, contentWorld: .defaultClient)
        try Task.checkCancellation()
        guard revision == documentRevision, destination.allows(view, fixture: fixture),
              last == saved else { throw Failure.invalidEvent }
        guard view.url == url, !view.isLoading, let visible = value as? String,
              visible.utf8.elementsEqual(expected.utf8) else {
            invalidateSelection()
            throw Failure.invalidEvent
        }
        switch destination {
        case let .development(store): last = try store.keepSelection(ConfirmedSelection(saved))
        case let .isolated(page):
            guard let ticket = receipts[id] else { throw Failure.invalidEvent }
            last = try page.library.keepSelection(ConfirmedSelection(saved), for: ticket)
        }
    }

    private func removeListener(from view: WKWebView) {
        let code = """
            const session = globalThis.__amberKeeperLive;
            if (session?.token === token) {
              session.events.abort();
              delete globalThis.__amberKeeperLive;
            }
            """
        view.callAsyncJavaScript(code, arguments: ["token":token], in: nil, in: .defaultClient,
                                 completionHandler: nil)
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        invalidateSelection()
        if case let .isolated(page) = destination, page.library.isCurrent(page.context) {
            _ = try? page.library.authorize(.off, on: page.context)
        }
    }

    func poll(_ view: WKWebView, fixture: String? = nil, waitWhenIdle: Bool = false) async throws -> String {
        awakened = false
        guard !stopped else { return "未开启本地保存" }
        guard destination.allows(view, fixture: fixture), !hasBoundView || boundView === view else { throw Failure.invalidEvent }
        if !hasBoundView { boundView = view; hasBoundView = true }
        guard let url = view.url, !view.isLoading,
              let host = site.url.host else { return "等待聊天页面" }
        if fixture == nil, let sourcePath, !site.permits(url) || url.path != sourcePath {
            invalidateSelection()
        }
        let revision = documentRevision
        let local = fixture != nil && url.absoluteString == "about:blank"
        guard local || (fixture == nil && url.scheme == "https" && url.host == host && url.port == nil &&
                        url.user == nil && url.password == nil &&
                        (url.path == site.url.path || site.permits(url))) else { needsAttention = true; return "此页不保存" }
        if !local && site.permits(url) { sourcePath = url.path }

        let cid = fixture ?? url.lastPathComponent
        pollRevision += 1
        let sequence = pollRevision
        let nextID = UUID().uuidString
        let args: [String: Any] = [
            "home": site.url.path, "origin": "https://\(host)", "path": url.path, "fixture": local, "site": site.rawValue,
            "waitWhenIdle": waitWhenIdle, "keepPrevious": retention == .full, "readAnswer": retention != .questions,
            "rules": rules.fields, "token": token, "conversation": fixture ?? "",
            "priorAck": previous.flatMap { $0.state == "complete" ? $0.id : nil } ?? "",
            "nextID": nextID, "ack": last.flatMap { $0.finished || $0.state == "question" ? $0.id : nil } ?? ""
        ]
        let value = try await view.callAsyncJavaScript(script, arguments: args, in: nil, contentWorld: .defaultClient)
        try Task.checkCancellation()
        guard sequence == pollRevision, documentRevision == revision, !view.isLoading, view.url == url,
              destination.allows(view, fixture: fixture), let data = value as? [String: Any] else { return "等待聊天页面" }
        let event = try JSONDecoder().decode(Event.self, from: JSONSerialization.data(withJSONObject: data))
        awakened = event.awakened == true
        generating = event.generating == true
        needsAttention = event.notice == "unconfirmed" || ["changed", "missing", "different", "unconfirmed"].contains(event.status)
        // The same poll can be the first sighting of the new prompt and the
        // final confirmation of its predecessor, before the two slots rotate.
        if retention == .full, let prior = event.prior, let old = (last?.id == prior.id ? last : previous),
           old.id == prior.id, old.conversation == cid,
           old.state != "complete", !prior.answer.isEmpty, prior.answer.utf8.count <= 4_000_000 {
            let confirmed = old.updating(answer: prior.answer, state: "complete")
            try persist(confirmed)
            if last?.id == old.id { last = confirmed } else { previous = confirmed }
        }
        // An in-flight reply can still complete while an unrelated Enter
        // remains unconfirmed. Persist it before reporting the pending gesture.
        let progress = try apply(event, cid: cid, url: url, local: local, nextID: nextID)
        switch event.notice ?? event.status {
        case "unconfirmed": return "未能确认上一次提交，可能漏记。请核对官网和本地记录。"
        case "submitting": return "等待官网确认提问"
        default: return progress
        }
    }

    private func apply(_ event: Event, cid: String, url: URL, local: Bool, nextID: String) throws -> String {
        switch event.status {
        case "changed", "missing", "different":
            return "页面已变化，暂时无法确认回答"
        case "turn": break
        default:
            if let last, last.conversation == cid { return summary(last) }
            return "已就绪 · 从下一次提交开始"
        }
        guard let id = event.id, let prompt = event.prompt, let conversation = event.conversation,
              conversation == cid, local || site.permits(url), prompt.utf8.count <= 1_000_000,
              (event.answer?.utf8.count ?? 0) <= 4_000_000 else { throw Failure.invalidEvent }

        if last?.id != id {
            guard id == nextID else { throw Failure.invalidEvent }
            let input = LocalTurn(id: id, site: site.rawValue, conversation: cid, prompt: prompt, answer: nil,
                                  state: retention == .full ? "pending" : "question", origin: destination.origin)
            try persist(input)
            if retention == .full { previous = last }
            last = retention == .curated ? input.updating(answer: nil, state: "pending") : input
            if retention == .questions { return summary(input) }
        }
        guard let saved = last, saved.conversation == cid, saved.prompt.utf8.elementsEqual(prompt.utf8)
        else { throw Failure.invalidEvent }
        guard retention != .questions, let text = event.answer, !text.isEmpty, !saved.finished else { return summary(saved) }
        let final = event.complete == true
        if !final && text.utf8.count <= (saved.answer?.utf8.count ?? 0) {
            return summary(saved)
        }
        let updated = saved.updating(answer: text, state: final ? "complete" : "partial")
        if retention == .full { try persist(updated) }
        last = updated
        return summary(updated)
    }

    private enum Failure: Error { case invalidEvent }

    private func summary(_ turn: LocalTurn) -> String {
        switch turn.state {
        case "kept": "已保留为精选回答"
        case "complete": retention == .curated ? "提问已存 · 回答尚未保存" : "这轮问答已保存"
        case "partial": retention == .curated ? "提问已存 · 回答尚未完成" : "已保留部分回答"
        case "question": "已保存提问 · 不保存回答"
        default: "提问已保存，等待回答"
        }
    }
}
