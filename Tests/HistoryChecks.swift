import WebKit

func checkHistory() throws {
    func turn(_ site: Site, _ id: String, _ prompt: String, _ answer: String?, _ state: String) -> LocalTurn {
        LocalTurn(id: UUID().uuidString, site: site.rawValue, conversation: id,
                  prompt: prompt, answer: answer, state: state)
    }
    let first = turn(.claude, "shared", "周末书展", "Sunday", "complete")
    let other = turn(.deepSeek, "shared", "周末书展", "秋季书展", "kept")
    let next = turn(.claude, "shared", "再试一次", nil, "question")
    let repeated = turn(.claude, "shared", "再试一次", "书展", "partial")
    let history = History([repeated, next, other, first])
    try require(history.position(of: next) == 2 && history.position(of: repeated) == 3,
                "Comparison columns distinguish identical submissions by original position")
    try require(history.threads.count == 2 && history.threads.first?.turns == [first, next, repeated],
                "Separate identical remote IDs across sites and preserve reading order")
    try require(history.hits("再试", site: nil, savedOnly: false, scope: .prompt).map(\.turn.id) == [repeated.id, next.id],
                "Repeated prompts have independent search destinations")
    try require(history.hits("sunday", site: .claude, savedOnly: false, scope: .answer).first?.id == first.reference,
                "Case-insensitive search locates the original answer")
    try require(history.hits("书展", site: .claude, savedOnly: false, scope: .answer).map(\.turn.id) == [repeated.id],
                "Site and answer scope intersect")
    try require(history.hits("", site: nil, savedOnly: true, scope: .all).map(\.turn.id) == [other.id],
                "Selections point to a turn, not the first message of a thread")
}

func checkRetention(_ rules: SiteRules) async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Records.sqlite")
    let store = try RecordStore.create(at: url)
    try require((try? LiveRecorder(site: .chatGPT, rules: rules, store: store, retention: .off)) == nil,
                "Disabled scope cannot create a recorder")
    let settings = WKWebViewConfiguration()
    settings.websiteDataStore = .nonPersistent()
    let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 700, height: 450), configuration: settings)
    page.loadHTMLString("<main></main><textarea id='prompt-textarea'></textarea>", baseURL: nil)
    let limit = ContinuousClock.now + .seconds(5)
    while page.isLoading && .now < limit { try await Task.sleep(for: .milliseconds(25)) }
    let id = "limited"
    let link = URL(string: "https://chatgpt.com/c/limited")!
    let wrong = URL(string: "https://chatgpt.com/c/elsewhere")!
    for scope in [Retention.questions, .curated] {
        let recorder = try LiveRecorder(site: .chatGPT, rules: rules, store: store, retention: scope)
        let answer = UUID().uuidString
        func poll() async throws { _ = try await recorder.poll(page, fixture: id) }
        try await poll()
        _ = try await page.callAsyncJavaScript("""
            const input = document.querySelector("textarea");
            input.value = "可复用的提问";
            input.dispatchEvent(new KeyboardEvent("keydown", {key:"Enter", bubbles:true}));
            input.value = "";
            document.querySelector("main").insertAdjacentHTML("beforeend",
              '<div data-turn="user">可复用的提问</div><div data-turn="assistant" data-is-streaming="false"><p class="markdown">' + text + '</p></div>');
            return true;
            """, arguments: ["text":answer], in: nil, contentWorld: .page)
        try await poll()
        try await Task.sleep(for: .milliseconds(1350))
        try await poll()
        let reopened = try RecordStore(url: url).list()
        let result = reopened[0]
        try require(result.state == "question" && result.answer == nil && !reopened.contains { $0.answer == answer },
                    "\(scope) unselected answers never reach the library")
        let bytes = try Data(contentsOf: url)
        try require(bytes.range(of: Data(answer.utf8)) == nil, "Unselected unique response absent from raw SQLite bytes")
        let report = try await PageComparison.read(page, site: .chatGPT, rules: rules, store: store, fixture: id)
        try require(report?.questionsOnly == true && report?.answers == 0 && report?.prompts == reopened.count &&
                    report?.matches == false, "Input-only history stays input-only during comparison")
        var checks = 0
        let revoked = try await PageComparison.read(page, site: .chatGPT, rules: rules, store: store, fixture: id,
                                                    isCurrent: {
            checks += 1
            return checks == 1
        })
        try require(checks == 2 && revoked == nil, "I07 an outstanding page comparison cannot publish after revocation")
        let forged = LocalTurn(id: result.id, site: result.site, conversation: id,
                               prompt: result.prompt, answer: "overwritten", state: "complete")
        try require((try? store.save(forged)) == nil, "Ordinary updates cannot promote an input-only record")
        try require(recorder.selectable(at: wrong) == nil, "Selection is bound to the originating URL")
        if scope == .questions {
            try require(recorder.selectable(at: link) == nil, "Input-only has no response buffer")
        } else {
            try require(recorder.selectable(at: link)?.answer == answer, "Only the current confirmed reply is selectable")
            _ = try await page.callAsyncJavaScript("""
                const input = document.querySelector("textarea");
                input.value = "这仍然是草稿";
                input.dispatchEvent(new KeyboardEvent("keydown", {key:"Enter", bubbles:true}));
                return true;
                """, arguments: [:], in: nil, contentWorld: .page)
            try await poll()
            try require(recorder.selectable(at: link)?.answer == answer, "Unposted Enter cannot discard a selectable answer")
            try require((try? await recorder.keep(id: UUID().uuidString, in: page, fixture: id)) == nil, "Reject stale selection")
            try await recorder.keep(id: result.id, in: page, fixture: id)
            let persisted = try RecordStore(url: url).list()
            try require(persisted[0].state == "kept" && persisted[0].answer == answer && persisted[1].answer == nil,
                        "Explicit selection survives reopen without touching other turns")
            try store.unmark(persisted[0])
            let unmarked = try store.list()[0]
            try require(unmarked.state == "complete" && unmarked.answer == answer &&
                        (try? store.unmark(persisted[0])) == nil, "Unmark preserves text and rejects a stale operation")
        }
        _ = try await page.callAsyncJavaScript("""
            const session = globalThis.__amberKeeperLive;
            session.candidate = { prompt: "unconfirmed", at: 0, from: "limited" };
            return true;
            """, arguments: [:], in: nil, contentWorld: .defaultClient)
        let warning = try await recorder.poll(page, fixture: id)
        try require(warning.contains("未能确认") && (try? store.list().count) == reopened.count,
                    "Expired submission is visible and cannot reuse a prior success")
        recorder.stop()
    }

    let guarded = try LiveRecorder(site: .chatGPT, rules: rules, store: store, retention: .curated)
    func generate(_ text: String) async throws -> LocalTurn {
        _ = try await guarded.poll(page, fixture: id)
        _ = try await page.callAsyncJavaScript("""
            const input = document.querySelector("textarea");
            input.value = value;
            input.dispatchEvent(new KeyboardEvent("keydown", {key:"Enter", bubbles:true}));
            input.value = "";
            document.querySelector("main").insertAdjacentHTML("beforeend",
              '<div data-turn="user">' + value + '</div><div data-turn="assistant" data-is-streaming="false"><p class="markdown">Original</p></div>');
            return true;
            """, arguments: ["value": text], in: nil, contentWorld: .page)
        _ = try await guarded.poll(page, fixture: id)
        try await Task.sleep(for: .milliseconds(1350))
        _ = try await guarded.poll(page, fixture: id)
        _ = try await guarded.poll(page, fixture: id)
        guard let value = guarded.selectable(at: link) else { throw NSError(domain: "Missing offer", code: 1) }
        return value
    }
    let original = try await generate("上一版")
    _ = try await page.callAsyncJavaScript("""
        document.querySelector("main").lastChild.querySelector("p").textContent = "New version";
        return true;
        """, arguments: [:], in: nil, contentWorld: .page)
    let stale: Void? = try? await guarded.keep(id: original.id, in: page, fixture: id)
    try require(stale == nil && guarded.selectable(at: link) == nil && (try? store.list().first?.answer) == nil,
                "Same-URL replacement rejects the old answer and leaves only the question")
    let refreshed = try await generate("刷新页面")
    guarded.invalidateSelection()
    try require(guarded.selectable(at: link) == nil, "Navigation invalidates selection immediately")
    let afterNavigation: Void? = try? await guarded.keep(id: refreshed.id, in: page, fixture: id)
    try require(afterNavigation == nil && (try? store.list().first?.state) == "question",
                "After reload an old confirmation cannot promote a question")
    guarded.stop()
}

func checkSearchScheduling() async throws {
    let entries = (0..<200).map { i in
        LocalTurn(id: "case-\(i)", site: "Claude", conversation: "t-\(i / 5)",
                  prompt: "试验 \(i)", answer: i == 8 ? "Café Ｍac" : "常规内容", state: "complete")
    }
    let workbench = Workbench(mode: .preview, sample: entries)
    try require(workbench.hits.count == 40, "Grouping is immediately available before searching")
    workbench.query = "常规"
    workbench.query = "cafe Mac"
    try require(workbench.searching, "Large history schedules work off the UI actor")
    let deadline = ContinuousClock.now + .seconds(5)
    while workbench.searching && .now < deadline { try await Task.sleep(for: .milliseconds(20)) }
    try require(workbench.hits.map(\.turn.id) == ["case-8"] && workbench.hits.first?.excerpt == "Café Ｍac",
                "Only the latest query publishes results and preserves original diacritics and width")
    workbench.query = "试验"
    workbench.query = ""
    try await Task.sleep(for: .milliseconds(200))
    try require(!workbench.searching && workbench.hits.count == 40,
                "Clearing a query cannot be undone by an older pending search")
    workbench.close()
}

func checkStaleLocalActions() throws {
    // The same local ID can exist in an independently opened space.
    let old = LocalTurn(id: "shared", site: "ChatGPT", conversation: "shared",
                        prompt: "再试一次", answer: "甲的回答", state: "complete")
    let current = LocalTurn(id: old.id, site: old.site, conversation: old.conversation,
                            prompt: old.prompt, answer: "乙的回答", state: old.state)
    let model = Workbench(mode: .preview, sample: [current])
    defer { model.close() }
    model.keep(old)
    try require(model.history.rows == [current], "I01 stale selection cannot mark a different answer with a reused local ID")
    model.focus(old)
    try require(model.returnedTurn == nil, "I04 stale focus cannot select a replacement record")
}

func checkReadingNavigation() throws {
    let names = ["甲", "乙", "丙"]
    let entries = names.map { name in
        LocalTurn(id: name, site: "Claude", conversation: "same", prompt: "小雨", answer: name + " 雨后又下雨", state: "complete")
    }
    let model = Workbench(mode: .preview, sample: entries)
    defer { model.close() }
    model.query = "小雨"
    try require(model.hits.map(\.excerpt) == ["甲 雨后又下雨", "乙 雨后又下雨", "丙 雨后又下雨"],
                "Same-title search distinguishes retained replies when the title already contains the query")
    model.query = "雨"
    try require(model.resultPosition == 1 && model.hits.count == 3 && model.hits[0].excerpt == "甲 雨后又下雨",
                "Search shows distinct answer context when the same word also matches repeated questions")
    model.stepMatch(1)
    try require(model.resultPosition == 2 && model.selected == entries[1].reference,
                "Next match moves by submission, including inside one thread")
    model.stepMatch(-1)
    model.stepMatch(-1)
    try require(model.resultPosition == 3 && model.selected == entries[2].reference,
                "Previous match wraps without guessing from the title")
    model.scope = .prompt
    try require(model.hits[0].excerpt == "小雨" && model.resultPosition == 1, "Question-only hits do not excerpt answer text")
    model.query = "空结果"
    model.stepMatch(1)
    try require(model.resultPosition == nil && model.selected == nil, "Empty search has no phantom position")
    model.query = "雨"
    model.page = .compare
    model.stepMatch(1)
    try require(model.selected == nil, "Search navigation is contained in the reader")
    model.library()
    model.query = ""
    model.stepMatch(1)
    try require(model.selected == nil, "Find-next leaves the normal conversation list alone")
}

func checkOrderedParallelSearch() async throws {
    let terms = ["雨", "cafe Ｍac", "\0答", "汉字", "不存在", "☕", "e\u{301}", "ＡＢ", "汉\0字"]
    let rows = (0..<16_013).map { index in
        LocalTurn(id: String(index), site: index.isMultiple(of: 2) ? "ChatGPT" : "Claude",
                  conversation: String(index % 61), prompt: index.isMultiple(of: 7) ? "雨天\0汉字 ☕" : "问",
                  answer: index.isMultiple(of: 5) ? "Café Mac\0答 ＡＢ" : "汉\0字", state: "complete")
    }
    let history = History(rows)
    let grouped = await history.search("", site: nil, savedOnly: false, scope: .all)
    try require(grouped.count == history.threads.count && Set(grouped.map(\.id)).count == grouped.count,
                "An empty large query groups conversations once rather than once per search partition")
    for query in terms {
        let literal = query.unicodeScalars.allSatisfy { (0x4E00...0x9FFF).contains($0.value) }
        func original(_ text: String) -> String {
            literal ? text : text.folding(options: History.searchOptions, locale: nil)
        }
        let needle = original(query)
        let expected = rows.filter {
            original($0.prompt).range(of: needle, options: .literal) != nil ||
            original($0.answer ?? "").range(of: needle, options: .literal) != nil
        }.map(\.reference)
        let found = await history.search(query, site: nil, savedOnly: false, scope: .all)
        try require(found.map(\.id) == expected && found.allSatisfy { $0.thread.id == $0.turn.key },
                    "Large search matches serial reference order and ownership, case \(terms.firstIndex(of: query) ?? 0)")
    }
    let task = Task { await history.search("cafe", site: nil, savedOnly: false, scope: .all) }
    task.cancel()
    let canceled = await task.value
    try require(canceled.isEmpty, "Canceled large queries never return a partially assembled result")
}
