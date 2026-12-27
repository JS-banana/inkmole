import Foundation
import WebKit

enum Retention: String, CaseIterable {
    case off = "不保存"
    case questions = "只存提问"
    case curated = "提问与精选"
    case full = "完整问答"

    var description: String {
        switch self {
        case .off: "不记录新的提问或回答。"
        case .questions: "只保留已发送的提问，不读取回答正文。"
        case .curated: "自动保存提问。最新完整回答可在下一次发送或离开会话前手动精选。"
        case .full: "保存提问和可见的回答正文。未生成完的内容会标为部分回答。"
        }
    }
}

// Owned by one enabled web view; no state is taken from the selected tab.
@MainActor
final class LiveRecorder {
    let retention: Retention
    private let token = UUID().uuidString
    private let site: Site
    private let rules: SiteRules
    private let script: String
    private let store: RecordStore
    private var documentRevision = 0
    private var last: LocalTurn?
    private var previous: LocalTurn?

    init(site: Site, rules: SiteRules, store: RecordStore, retention: Retention = .full) throws {
        guard retention != .off else { throw Failure.invalidEvent }
        self.retention = retention
        self.site = site
        self.rules = rules
        self.store = store
        self.script = try pageScript("Live")
    }

    private struct Event: Decodable {
        struct Completion: Decodable { let id, answer: String }
        let prior: Completion?
        let status: String
        let notice: String?
        let id, conversation, prompt, answer: String?
        let complete: Bool?
    }

    func selectable(at url: URL?) -> LocalTurn? {
        guard retention == .curated, let last, last.state == "complete",
              let url, site.permits(url), last.conversation == url.lastPathComponent else { return nil }
        return last
    }

    func invalidateSelection() {
        guard retention == .curated else { return }
        documentRevision += 1
        last = nil
    }

    // Revalidate in the current isolated world. Only the ID is sent to WebKit;
    // cached answer text stays on the native side until the exact check passes.
    func keep(id: String, in view: WKWebView, fixture: String? = nil) async throws {
        guard retention == .curated, let saved = last, saved.id == id, saved.state == "complete",
              let expected = saved.answer, let url = view.url, !view.isLoading,
              let host = site.url.host else { throw Failure.invalidEvent }
        let local = fixture != nil && url.absoluteString == "about:blank"
        guard local || (fixture == nil && site.permits(url)), saved.conversation == (fixture ?? url.lastPathComponent)
        else { throw Failure.invalidEvent }

        let revision = documentRevision
        let arguments: [String: Any] = [
            "token": token, "id": id, "origin": "https://\(host)", "path": url.path, "fixture": local,
            "site": site.rawValue, "rules": rules.fields, "conversation": saved.conversation
        ]
        let value = try await view.callAsyncJavaScript(pageScript("Select"), arguments: arguments,
                                                       in: nil, contentWorld: .defaultClient)
        try Task.checkCancellation()
        guard revision == documentRevision, last?.id == id, last?.state == "complete" else { throw Failure.invalidEvent }
        guard view.url == url, !view.isLoading, let visible = value as? String,
              visible.utf8.elementsEqual(expected.utf8) else {
            invalidateSelection()
            throw Failure.invalidEvent
        }
        last = try store.keep(saved)
    }

    func stop(_ view: WKWebView) {
        documentRevision += 1
        last = nil
        previous = nil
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

    func poll(_ view: WKWebView, fixture: String? = nil) async throws -> String {
        guard let url = view.url,
              let host = site.url.host else { return "等待聊天页面" }
        if retention == .curated, fixture == nil, let saved = last,
           !site.permits(url) || url.lastPathComponent != saved.conversation {
            invalidateSelection()
        }
        let revision = documentRevision
        let local = fixture != nil && url.absoluteString == "about:blank"
        guard local || (url.scheme == "https" && url.host == host && url.port == nil
                        && (url.path == site.url.path || site.permits(url))) else { return "此页不保存" }

        let cid = fixture ?? url.lastPathComponent
        let args: [String: Any] = [
            "home": site.url.path, "origin": "https://\(host)", "path": url.path, "fixture": local, "site": site.rawValue,
            "keepPrevious": retention == .full, "readAnswer": retention != .questions,
            "rules": rules.fields, "token": token, "conversation": fixture ?? "",
            "priorAck": previous.flatMap { $0.state == "complete" ? $0.id : nil } ?? "",
            "nextID": UUID().uuidString, "ack": last.flatMap { $0.finished || $0.state == "question" ? $0.id : nil } ?? ""
        ]
        let value = try await view.callAsyncJavaScript(script, arguments: args, in: nil, contentWorld: .defaultClient)
        try Task.checkCancellation()
        guard documentRevision == revision, view.url == url, let data = value as? [String: Any] else { return "等待聊天页面" }
        let event = try JSONDecoder().decode(Event.self, from: JSONSerialization.data(withJSONObject: data))
        // The same poll can be the first sighting of the new prompt and the
        // final confirmation of its predecessor, before the two slots rotate.
        if retention == .full, let prior = event.prior, let old = (last?.id == prior.id ? last : previous),
           old.id == prior.id, old.conversation == cid,
           old.state != "complete", !prior.answer.isEmpty, prior.answer.utf8.count <= 4_000_000 {
            let confirmed = LocalTurn(id: old.id, site: old.site, conversation: cid,
                                      prompt: old.prompt, answer: prior.answer, state: "complete")
            try store.save(confirmed)
            if last?.id == old.id { last = confirmed } else { previous = confirmed }
        }
        // An in-flight reply can still complete while an unrelated Enter
        // remains unconfirmed. Persist it before reporting the pending gesture.
        let progress = try apply(event, cid: cid, url: url, local: local)
        switch event.notice ?? event.status {
        case "unconfirmed": return "未能确认上一次提交，可能漏记。请核对官网和本地记录。"
        case "submitting": return "等待官网确认提问"
        default: return progress
        }
    }

    private func apply(_ event: Event, cid: String, url: URL, local: Bool) throws -> String {
        switch event.status {
        case "changed", "missing", "different":
            return "页面已变化，暂时无法确认回答"
        case "turn": break
        default:
            if let last, last.conversation == cid { return summary(last) }
            return "已就绪 · 只记录新提问"
        }
        guard let id = event.id, let prompt = event.prompt, let conversation = event.conversation,
              conversation == cid, local || site.permits(url), prompt.utf8.count <= 1_000_000,
              (event.answer?.utf8.count ?? 0) <= 4_000_000 else { throw Failure.invalidEvent }

        if last?.id != id {
            let turn = LocalTurn(id: id, site: site.rawValue, conversation: cid,
                                 prompt: prompt, answer: nil, state: "pending")
            if retention == .full {
                try store.save(turn)
                previous = last
            } else {
                let input = LocalTurn(id: id, site: site.rawValue, conversation: cid, prompt: prompt,
                                      answer: nil, state: "question")
                try store.save(input)
                if retention == .questions { last = input; return summary(input) }
            }
            last = turn
        }
        guard let saved = last, saved.conversation == cid, saved.prompt.utf8.elementsEqual(prompt.utf8)
        else { throw Failure.invalidEvent }
        guard retention != .questions, let text = event.answer, !text.isEmpty, !saved.finished else { return summary(saved) }
        let final = event.complete == true
        if !final && text.utf8.count <= (saved.answer?.utf8.count ?? 0) {
            return summary(saved)
        }
        let updated = LocalTurn(id: id, site: site.rawValue, conversation: cid, prompt: prompt,
                                answer: text, state: final ? "complete" : "partial")
        if retention == .full { try store.save(updated) }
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
