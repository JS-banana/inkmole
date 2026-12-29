import WebKit

// Never send saved prompts to a web view. Compare ordered UTF-8 on the host,
// including duplicate questions, and discard the page text after reporting.
struct PageComparison {
    let visible, saved, prompts, answers, complete: Int
    let pending, ambiguous, questionsOnly: Bool
    let verifiedRange: ClosedRange<Int>?

    var title: String {
        if saved == 0 { return "本地还没有这段会话" }
        if questionsOnly { return "仅核对提问" }
        if matches { return "本页与本地记录一致" }
        if sameText { return "本页文字一致，含未完成回答" }
        if verifiedRange != nil { return "已核对部分记录" }
        return "未能确认本页与本地记录一致"
    }

    private var sameText: Bool {
        saved > 0 && saved == visible && prompts == saved && answers == saved && !pending && !ambiguous
    }

    var matches: Bool { sameText && complete == saved }

    var summary: String {
        let counts = "网页可见 \(visible) 轮，本地 \(saved) 轮。"
        if pending { return counts + "网页还在生成，请稍后再核对。" }
        if saved == 0 { return "没有可对照的本地记录，未读取网页正文。" }
        if questionsOnly {
            guard visible == saved, !ambiguous else { return counts + "无法逐轮核对，未读取回答正文。" }
            return counts + "提问一致 \(prompts) 轮。根据保存范围，未读取回答正文。"
        }
        if let verifiedRange {
            let span = verifiedRange.lowerBound == verifiedRange.upperBound
                ? "\(verifiedRange.lowerBound)" : "\(verifiedRange.lowerBound) 至 \(verifiedRange.upperBound)"
            return counts + "可见问答与本地第 \(span) 轮逐字节一致。其余记录未核对。"
        }
        if visible != saved || ambiguous {
            return counts + "轮数不同或无法逐轮配对，未推断缺失内容。"
        }
        return counts + "按顺序逐字节核对，提问一致 \(prompts) 轮，回答一致 \(answers) 轮。本地已完成 \(complete) 轮。"
    }

    private struct Transcript: Decodable {
        struct Row: Decodable { let prompt: String; let answer: String? }
        let rows: [Row]
        let pending, ambiguous, leadingReply: Bool
    }

    static func read(_ view: WKWebView, site: Site, rules: SiteRules, store: RecordStore?,
                     fixture: String? = nil, limitToQuestions: Bool = false,
                     isCurrent: () -> Bool = { true }) async throws -> PageComparison? {
        try await read(view, site: site, rules: rules, fixture: fixture, limitToQuestions: limitToQuestions,
                       isCurrent: isCurrent) { id in
            try store?.list(in: (site.rawValue, id)) ?? []
        }
    }

    static func read(_ page: AccountPage, rules: SiteRules, limitToQuestions: Bool = false) async throws -> PageComparison? {
        let context = page.context
        let remote = context.conversation.remote
        return try await read(page.view, site: context.owner.site, rules: rules, fixture: remote,
                              limitToQuestions: limitToQuestions || context.policy == .questions || context.policy == .curated,
                              isCurrent: { page.allows(page.view, fixture: remote) }) { _ in
            try page.library.comparisonRows(in: context)
        }
    }

    private static func read(_ view: WKWebView, site: Site, rules: SiteRules, fixture: String?,
                             limitToQuestions: Bool, isCurrent: () -> Bool,
                             load: (String) throws -> [LocalTurn]) async throws -> PageComparison? {
        guard !Task.isCancelled, isCurrent(), let url = view.url, let host = site.url.host else { return nil }
        let local = fixture != nil && url.absoluteString == "about:blank"
        guard local || (fixture == nil && site.permits(url)) else { return nil }
        let records = try load(fixture ?? url.lastPathComponent)
        guard !records.isEmpty else {
            return PageComparison(visible: 0, saved: 0, prompts: 0, answers: 0, complete: 0, pending: false,
                                  ambiguous: false, questionsOnly: true, verifiedRange: nil)
        }
        // A visible slice cannot reliably identify the exact missing answer.
        // For mixed scopes, compare prompts only across the whole page.
        let limited = limitToQuestions || records.contains { $0.state == "question" || $0.state == "removed" }
        let arguments: [String: Any] = [
            "readAnswer": !limited,
            "origin": "https://\(host)", "path": url.path, "fixture": local,
            "rules": rules.fields, "site": site.rawValue
        ]
        let value = try await view.callAsyncJavaScript(pageScript("Compare"), arguments: arguments,
                                                       in: nil, contentWorld: .defaultClient)
        guard !Task.isCancelled, isCurrent(), view.url == url, let data = value as? [String: Any] else { return nil }
        let page = try JSONDecoder().decode(Transcript.self, from: JSONSerialization.data(withJSONObject: data))
        let visible = page.rows.count
        var questions = 0, responses = 0
        var range: ClosedRange<Int>?
        if !page.ambiguous && !page.pending && visible > 0 && visible <= records.count {
            // A unique contiguous match is evidence about those rows only.
            // Never align different conversations or infer a missing answer.
            for offset in 0...(records.count - visible) {
                var exact = true
                for (index, row) in page.rows.enumerated() {
                    let turn = records[records.count - 1 - offset - index]
                    let samePrompt = row.prompt.utf8.elementsEqual(turn.prompt.utf8)
                    let sameAnswer = row.answer.map { $0.utf8.elementsEqual((turn.answer ?? "").utf8) } == true
                    if visible == records.count {
                        if samePrompt { questions += 1 }
                        if sameAnswer { responses += 1 }
                    } else if !samePrompt || !sameAnswer || !turn.finished {
                        exact = false
                        break
                    }
                }
                if visible < records.count && exact {
                    if range != nil { range = nil; break }
                    range = (offset + 1)...(offset + visible)
                }
            }
        }
        return PageComparison(visible: visible, saved: records.count, prompts: questions, answers: responses,
                              complete: records.filter { $0.finished }.count,
                              pending: page.pending, ambiguous: page.ambiguous || page.leadingReply, questionsOnly: limited,
                              verifiedRange: range)
    }
}
