import Foundation

func checkComparison() async throws {
    func make(_ prompt: String, answer: String? = "示例回答") -> LocalTurn {
        LocalTurn(id: UUID().uuidString, site: "Claude", conversation: "a", prompt: prompt,
                  answer: answer, state: answer == nil ? "question" : "complete")
    }
    let a = make("é"), b = make("e\u{301}"), c = make("é"), d = make("é")
    var group = Comparison()
    group.toggle(make("题", answer: nil))
    try require(group.ids.isEmpty, "No response copied into a comparison from a prompt-only turn")
    group.toggle(a)
    group.toggle(c)
    try require(group.ids == [a.reference, c.reference] && Comparison.sharedQuestion([a,c]) == a.prompt,
                "Explicitly compare two independent attempts in the same chat")
    group.toggle(b)
    group.toggle(d)
    try require(group.ids == [a.reference,c.reference,b.reference] && Comparison.sharedQuestion([a,b,c]) == nil,
                "Different UTF-8 forms do not count as the same prompt and three is the limit")
    group.toggle(c)
    try require(group.turns(in: History([b,d,c,a])).map(\.id) == [a.id,b.id], "Order follows selection, not insertion")

    let run = Rehearsal()
    run.targets = [.claude]
    run.prepare()
    try require(run.request == nil, "Require multiple targets before comparison")
    run.targets = Set(Site.allCases)
    run.draft = "有空行\n\n    test"
    run.prepare()
    run.draft = "改变预览后的输入"
    run.targets = []
    run.start()
    let snapshot = run.request
    run.start()
    try require(run.request == snapshot && snapshot?.question == "有空行\n\n    test" && run.outcomes.count == 3,
                "One confirmation uses an immutable question and target list")
    run.stop(.claude)
    try await Task.sleep(for: .seconds(2))
    try require(run.outcomes[.claude] == .stopped && run.outcomes[.deepSeek] == .failed,
                "Stopping one branch and another failure do not cancel the group")
    let success = run.outcomes[.chatGPT]
    run.retry(.deepSeek)
    run.retry(.chatGPT)
    try require(success != nil && success == run.outcomes[.chatGPT] && run.outcomes[.deepSeek] == .running,
                "Retry only the chosen unsuccessful branch")
    run.choose(.chatGPT)
    try require(run.adopted == .chatGPT, "Only a successful response can be adopted")
    run.follow(.chatGPT)
    let branch = run.current
    try require(branch.parentExcerpt != nil && branch.draft.isEmpty && run.label(for: .chatGPT).contains("已选用"),
                "Follow-up references its chosen parent while the composer starts empty")
    branch.draft = "继续"
    branch.prepare()
    branch.start()
    try require(branch.request?.targets == [.chatGPT] && branch.request?.parent == .chatGPT && branch.request?.id != snapshot?.id,
                "A follow-up starts on the selected branch only")
    run.backToGroup()
    try require(run.current === run && run.request == snapshot && run.adopted == .chatGPT,
                "Returning to comparison preserves the group and chosen answer")
    run.follow(.chatGPT)
    try require(run.current === branch && branch.draft == "继续", "Reopening a branch keeps its draft")
    run.reset()
    try await Task.sleep(for: .seconds(2))
    try require(run.outcomes.isEmpty && run.request == nil, "Delayed results cannot write into a replacement draft")
    let uncertain = Rehearsal()
    uncertain.scenario = .unconfirmed
    uncertain.prepare()
    uncertain.scenario = .normal
    uncertain.start()
    try await Task.sleep(for: .seconds(2))
    uncertain.retry(.deepSeek)
    uncertain.choose(.deepSeek)
    uncertain.follow(.deepSeek)
    try require(uncertain.outcomes[.deepSeek] == .unconfirmed && uncertain.adopted == nil && uncertain.current === uncertain,
                "Unknown delivery cannot be retried, chosen or continued as an answer")
    uncertain.reset()
    for site in Site.allCases {
        try require(site.conversationURL("ok-1").map(site.permits) == true &&
                    site.conversationURL("../auth") == nil && site.conversationURL("a?token=2") == nil,
                    "\(site.rawValue) resume links are restricted to the official conversation route")
    }
}

func checkRevokedBranch() async throws {
    let run = Rehearsal { _ in .answered("临时原文") }
    run.prepare()
    run.start()
    while run.outcomes.values.contains(.running) { await Task.yield() }
    run.choose(.chatGPT)
    run.follow(.chatGPT)
    let stale = run.current
    stale.draft = "分支草稿"
    stale.prepare()
    run.reset()
    try require(stale.parentExcerpt == nil && stale.draft.isEmpty && stale.request == nil && run.adopted == nil,
                "I04 discarded branch releases its excerpt and unconfirmed question")
}

func checkProfileComparison() async throws {
    let f = AccountSample()
    let library = try f.library()
    let model = Workbench(isolated: library)
    defer { model.close() }
    let run = model.trial
    run.targets = [.chatGPT, .claude]
    run.draft = "只属于第一次预览"
    run.prepare()
    try library.select(f.b.key)
    run.start()
    try require(run.request == nil && run.outcomes.isEmpty && run.draft != "只属于第一次预览",
                "I04 changing one unconfirmed target invalidates the entire preview")
    run.scenario = .normal
    run.targets = [.chatGPT, .claude]
    run.prepare()
    run.start()
    let deadline = ContinuousClock.now + .seconds(5)
    while run.outcomes[.chatGPT] == .running && .now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    run.choose(.chatGPT)
    run.follow(.chatGPT)
    let old = run.current
    old.draft = "不再有效"
    old.prepare()
    try library.select(f.a.key)
    old.draft = "过期引用"
    old.prepare()
    run.retry(.chatGPT)
    try require(run.adopted == nil && run.current === run && old.parentExcerpt == nil &&
                old.request == nil && run.visibleTargets == [.claude] && run.outcomes[.chatGPT] == nil,
                "I04 revoked target cannot be retried, adopted or receive a stale branch preview")
    while run.outcomes[.claude] == .running && .now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    run.choose(.claude)
    try require(run.adopted == .claude && run.visibleTargets == [.claude] && run.outcomes[.chatGPT] == nil,
                "I06 a different site's existing attempt and adoption survive a same-site account switch")
}

func checkComparisonPairs() throws {
    let keys = ["first", "second", "third"]
    var pair = ComparisonPair<String>()
    try require(pair.columns(keys, width: 800) == ["first", "second"] && pair.columns(keys, width: 984) == keys,
                "Narrow comparison keeps two answers visible and wide windows show three")
    pair.show("third", in: keys)
    try require(pair.columns(keys, width: 800) == ["first", "third"], "Switch the third answer in without moving the left one")
    pair.pin("third", in: keys)
    pair.show("second", in: keys)
    pair.show("third", in: keys)
    try require(pair.columns(keys, width: 800) == ["third", "second"] &&
                pair.columns(["second"], width: 800) == ["second"], "Pinning cannot duplicate a column")
    pair.reconcile(["first", "third"])
    try require(pair.columns(["first", "third"], width: 800) == ["third", "first"],
                "Removing the right answer keeps the pinned reference on the left despite index changes")
    pair.reconcile(["first"])
    try require(pair.columns(keys, width: 800) == ["first", "second"], "Re-adding a removed answer does not restore its stale pin")
}
