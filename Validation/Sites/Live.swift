import Foundation
import WebKit

extension RecordStore {
    static var location: URL {
        get throws {
            let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: false)
            return support.appending(path: "AmberKeeper Dev/Library/Records.sqlite")
        }
    }
}

// Owned by one enabled web view; no state is taken from the selected tab.
@MainActor
final class LiveRecorder {
    private let token = UUID().uuidString
    private let site: Site
    private let rules: SiteRules
    private let script: String
    private let store: RecordStore
    private var last: LocalTurn?
    private var previous: LocalTurn?

    init(site: Site, rules: SiteRules, store: RecordStore) throws {
        self.site = site
        self.rules = rules
        self.store = store
        self.script = try pageScript("Live")
    }

    private struct Event: Decodable {
        struct Completion: Decodable { let id, answer: String }
        let prior: Completion?
        let status: String
        let id, conversation, prompt, answer: String?
        let complete, pending, ended: Bool?
        let strategy: String?
        let users, count: Int?
    }

    func stop(_ view: WKWebView) {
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
        let local = fixture != nil && url.absoluteString == "about:blank"
        guard local || (url.scheme == "https" && url.host == host && url.port == nil
                        && (url.path == site.url.path || site.permits(url))) else { return "此页不保存" }

        let cid = fixture ?? url.lastPathComponent
        let args: [String: Any] = [
            "home": site.url.path, "origin": "https://\(host)", "path": url.path, "fixture": local, "site": site.rawValue,
            "rules": rules.fields, "token": token, "conversation": fixture ?? "",
            "priorAck": previous.flatMap { $0.state == "complete" ? $0.id : nil } ?? "",
            "nextID": UUID().uuidString, "ack": last.flatMap { $0.state == "complete" ? $0.id : nil } ?? ""
        ]
        let value = try await view.callAsyncJavaScript(script, arguments: args, in: nil, contentWorld: .defaultClient)
        try Task.checkCancellation()
        guard view.url == url, let data = value as? [String: Any] else { return "等待聊天页面" }
        let event = try JSONDecoder().decode(Event.self, from: JSONSerialization.data(withJSONObject: data))
        // The same poll can be the first sighting of the new prompt and the
        // final confirmation of its predecessor, before the two slots rotate.
        if let prior = event.prior, let old = (last?.id == prior.id ? last : previous),
           old.id == prior.id, old.conversation == cid,
           old.state != "complete", !prior.answer.isEmpty, prior.answer.utf8.count <= 4_000_000 {
            let confirmed = LocalTurn(id: old.id, site: old.site, conversation: cid,
                                      prompt: old.prompt, answer: prior.answer, state: "complete")
            try store.save(confirmed)
            if last?.id == old.id { last = confirmed } else { previous = confirmed }
        }
        let detail = " · \(event.strategy ?? "-") \(event.users ?? 0)/\(event.count ?? 0)"
        switch event.status {
        case "submitting": return "等待官网显示新提问" + detail
        case "changed": return "会话位置变动或同文歧义，保留已保存的记录" + detail
        case "missing": return "页面未显示提问" + detail
        case "different": return "页面提问已变化，暂停关联" + detail
        case "turn": break
        default:
            if let last, last.conversation == cid && last.state == "complete" { return summary(last) }
            return "已就绪 · 只保存开启后新发送的对话"
        }
        guard let id = event.id, let prompt = event.prompt, let conversation = event.conversation,
              conversation == cid, local || site.permits(url), prompt.utf8.count <= 1_000_000,
              (event.answer?.utf8.count ?? 0) <= 4_000_000 else { throw Failure.invalidEvent }

        if last?.id != id {
            let turn = LocalTurn(id: id, site: site.rawValue, conversation: cid,
                                 prompt: prompt, answer: nil, state: "pending")
            try store.save(turn)
            previous = last
            last = turn
        }
        guard let saved = last, saved.conversation == cid, saved.prompt.utf8.elementsEqual(prompt.utf8)
        else { throw Failure.invalidEvent }
        guard let text = event.answer, !text.isEmpty, saved.state != "complete" else { return summary(saved) }
        let final = event.complete == true
        if !final && text.utf8.count <= (saved.answer?.utf8.count ?? 0) {
            let reason = event.pending == true ? "生成中" : event.ended == true ? "复核中" : "未见结束控件"
            return summary(saved) + " · " + reason + " " + (event.strategy ?? "")
        }
        let updated = LocalTurn(id: id, site: site.rawValue, conversation: cid, prompt: prompt,
                                answer: text, state: final ? "complete" : "partial")
        try store.save(updated)
        last = updated
        return summary(updated)
    }

    private enum Failure: Error { case invalidEvent }

    private func summary(_ turn: LocalTurn) -> String {
        let progress = switch turn.state {
        case "complete": "问答已保存"
        case "partial": "已保存部分回答，尚未确认结束"
        default: "提问已保存，等待回答"
        }
        return "\(progress) · 提问 \(turn.prompt.utf8.count) 字节 · 回答 \(turn.answer?.utf8.count ?? 0) 字节"
    }
}
