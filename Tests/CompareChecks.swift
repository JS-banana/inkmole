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
    try require(group.ids == [a.id, c.id] && Comparison.sharedQuestion([a,c]) == a.prompt,
                "Explicitly compare two independent attempts in the same chat")
    group.toggle(b)
    group.toggle(d)
    try require(group.ids == [a.id,c.id,b.id] && Comparison.sharedQuestion([a,b,c]) == nil,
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
