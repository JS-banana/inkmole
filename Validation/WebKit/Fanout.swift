import WebKit

extension Validation {
    /// All targets are fixtures. A Site value here is just an independent slot:
    /// never construct website URLs, load stored profiles, or reach the internet.
    static func compareOneQuestion(http: Browser, https: Browser, other: Browser) async throws {
        let receivers: [Site: Browser] = [.chatGPT: http, .claude: https, .deepSeek: other]
        let initial = receivers.mapValues { $0.requests.count }
        var attempts: [Rehearsal.Attempt] = []
        let group = Rehearsal { attempt in
            guard let receiver = receivers[attempt.site], receiver.page.url?.host == "127.0.0.1" else { return .failed }
            attempts.append(attempt)
            do {
                // A serial sender could never reach this barrier.
                try await eventually("All three scheduled") { attempts.count >= 3 }
                let reply = try await ask(receiver, id: attempt.id.uuidString, prompt: attempt.request.question,
                                          stop: attempt.scenario == .failed)
                return attempt.scenario == .failed ? .stopped : .answered(reply)
            } catch { return .failed }
        }
        let question = "共同输入 \(UUID().uuidString)\n\n    print(\"🌧️\")\n"
        group.draft = question
        group.prepare()
        group.start()
        group.start()
        try await eventually("Same question, three isolated views") {
            group.outcomes.count == 3 && !group.outcomes.values.contains(.running)
        }
        try require(attempts.count == 3 && Set(attempts.map(\.site)).count == 3 &&
                    Set(attempts.map(\.request.id)).count == 1 &&
                    attempts.allSatisfy { $0.request.question.utf8.elementsEqual(question.utf8) },
                    "Same immutable question and batch ID, one independent attempt per destination")
        try require(group.outcomes[.chatGPT] == .answered("这是来自 Rust 的独立回复。") &&
                    group.outcomes[.claude] == .answered("这是来自 HTTPS 的独立回复。") &&
                    group.outcomes[.deepSeek] == .stopped, "Two completed destinations and one stopped stream")
        group.retry(.chatGPT)
        group.retry(.deepSeek)
        try await eventually("Retry the stopped destination") {
            group.outcomes[.deepSeek] == .answered("这是来自 HTTPS 的独立回复。")
        }
        try require(attempts.count == 4 && Set(attempts.map(\.id)).count == 4 &&
                    attempts.last?.site == .deepSeek && attempts.last?.request == group.request &&
                    receivers.allSatisfy { pair in
                        pair.value.requests.count == initial[pair.key]! + (pair.key == .deepSeek ? 2 : 1)
                    }, "Confirmed single-target retry changed request counts by 1/1/2")
        group.follow(.claude)
        let follow = group.current
        follow.draft = "只沿这一列继续"
        follow.prepare()
        follow.start()
        try await eventually("Follow-up on the chosen site") {
            follow.outcomes[.claude] == .answered("这是来自 HTTPS 的独立回复。")
        }
        try require(attempts.count == 5 && attempts.last?.request.targets == [.claude] &&
                    attempts.last?.request.id != group.request?.id &&
                    receivers.allSatisfy { pair in
                        pair.value.requests.count == initial[pair.key]! + (pair.key == .chatGPT ? 1 : 2)
                    }, "Single-destination follow-up changed request counts to 1/2/2")
        group.reset()
    }
}
