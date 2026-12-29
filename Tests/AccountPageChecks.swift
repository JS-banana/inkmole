import WebKit

/// Use the shipping DOM rules on distinct, nonpersistent about:blank pages only.
func checkAccountPages(_ rules: SiteRules) async throws {
    let f = AccountSample()
    let library = try AccountLibrary(profiles: f.profiles)
    try library.unlock(f.personal, selecting: [f.a.key, f.c.key])
    let model = Workbench(isolated: library)
    defer { model.close() }
    let link = Site.chatGPT.conversationURL("shared")!

    func fixture(_ profile: AccountProfile, _ policy: Retention) async throws -> AccountPage {
        let tab = try AccountPage(isolated: library, profile: profile, url: link, evidence: profile.principal)
        tab.view.loadHTMLString("<main></main><textarea id='prompt-textarea'></textarea>", baseURL: nil)
        let deadline = ContinuousClock.now + .seconds(5)
        while tab.view.isLoading && .now < deadline { try await Task.sleep(for: .milliseconds(25)) }
        return try tab.authorizing(policy)
    }

    func post(_ text: String, on page: AccountPage, with recorder: LiveRecorder) async throws {
        let view = page.view
        _ = try await recorder.poll(view, fixture: "shared")
        _ = try await view.callAsyncJavaScript("""
            const input = document.querySelector("textarea");
            input.value = "再试一次";
            input.dispatchEvent(new KeyboardEvent("keydown", {key:"Enter", bubbles:true}));
            input.value = "";
            document.querySelector("main").insertAdjacentHTML("beforeend",
              '<div data-turn="user">再试一次</div><div data-turn="assistant" data-is-streaming="false"><p class="markdown"></p></div>');
            document.querySelector("main").lastChild.firstChild.textContent = answer;
            return true;
            """, arguments: ["answer": text], in: nil, contentWorld: .page)
        _ = try await recorder.poll(view, fixture: "shared")
        try await Task.sleep(for: .milliseconds(1300))
        _ = try await recorder.poll(view, fixture: "shared")
    }

    let a = try await fixture(f.a, .curated)
    let recorderA = try LiveRecorder(page: a, rules: rules)
    let secret = UUID().uuidString
    try await post(secret, on: a, with: recorderA)
    guard let offered = recorderA.selectable(at: link) else { throw NSError(domain: "Missing isolated selection", code: 1) }
    try require(model.history.rows.count == 1 && model.history.rows[0].answer == nil &&
                offered.origin == .account(f.a.key, .standard) && offered.answer == secret,
                "I01 a scoped candidate stays transient on its own page")
    let report = try await PageComparison.read(a, rules: rules)
    try require(report?.questionsOnly == true && report?.prompts == 1 && report?.answers == 0,
                "I07 scoped comparison of an unselected answer reads only the prompt")
    let changing = Task { try library.identify(a.context, evidence: f.b.principal) }
    let stale: Void? = try? await recorderA.keep(id: offered.id, in: a.view, fixture: "shared")
    _ = try await changing.value
    let staleReport = try await PageComparison.read(a, rules: rules)
    try require(stale == nil && staleReport == nil && recorderA.selectable(at: link) == nil &&
                model.history.rows[0].answer == nil && model.problem == IdentityStatus.changed.explanation,
                "I05 a same-document identity change revokes a real WebKit selection and one-shot read")
    let session = try await a.view.callAsyncJavaScript("return !!globalThis.__amberKeeperLive", arguments: [:],
                                                       in: nil, contentWorld: .defaultClient)
    try require(session as? Bool == false, "I05 revocation also removes the isolated-world listener and offer")
    try library.select(f.b.key)
    let b = try await fixture(f.b, .full)
    let recorderB = try LiveRecorder(page: b, rules: rules)
    let wrongView = try? await recorderB.poll(a.view, fixture: "shared")
    let wrongPath = try? await recorderB.poll(b.view, fixture: "other")
    try require(wrongView == nil && wrongPath == nil && model.history.rows.isEmpty,
                "I01 view and conversation cannot be borrowed from another profile")
    try await post("乙的回答", on: b, with: recorderB)
    let bReport = try await PageComparison.read(b, rules: rules)
    try require(bReport?.matches == true && bReport?.saved == 1 && model.history.rows.count == 1 &&
                model.history.rows.first?.answer == "乙的回答" && model.history.rows.first?.origin == .account(f.b.key, .standard),
                "I01 same site, URL and question verify against B alone")
    let lower = try b.authorizing(.questions)
    let questions = try LiveRecorder(page: lower, rules: rules)
    try await post(UUID().uuidString, on: lower, with: questions)
    let raised = try lower.authorizing(.curated)
    let promoted = try LiveRecorder(page: raised, rules: rules)
    try await post("乙的另一条", on: raised, with: promoted)
    guard let choice = promoted.selectable(at: link) else { throw NSError(domain: "Missing B offer", code: 1) }
    try await promoted.keep(id: choice.id, in: raised.view, fixture: "shared")
    try require(model.history.rows.map(\.state) == ["kept", "question", "complete"] &&
                model.history.rows.map(\.answer) == ["乙的另一条", nil, "乙的回答"],
                "I07 only a newly confirmed scoped answer may become a stored selection")
    try await post("不应跨空间", on: raised, with: promoted)
    try require(promoted.selectable(at: link) != nil, "I04 prepare a fresh pending selection before locking")
    library.lock()
    try require(promoted.selectable(at: link) == nil && model.history.rows.isEmpty, "I04 lock immediately releases the page candidate")
    try library.unlock(f.personal, selecting: [f.a.key])
    try require(model.history.rows.count == 1 && model.history.rows[0].answer == nil &&
                model.history.hits(secret, site: nil, savedOnly: false, scope: .all).isEmpty,
                "I05 reselecting A cannot reveal a revoked offer or a stored answer from B")
    let reloaded = try await fixture(f.a, .curated)
    let old = try LiveRecorder(page: reloaded, rules: rules)
    try await post("刷新前的候选", on: reloaded, with: old)
    try require(old.selectable(at: link) != nil, "I05 prior document has a valid candidate")
    reloaded.view.loadHTMLString("<main>another document</main>", baseURL: nil)
    let deadline = ContinuousClock.now + .seconds(5)
    while reloaded.view.isLoading && .now < deadline { try await Task.sleep(for: .milliseconds(25)) }
    try require(reloaded.view.url?.absoluteString == "about:blank" && !library.isCurrent(reloaded.context) &&
                old.selectable(at: link) == nil, "I05 real same-URL navigation revokes the previous document")
}
