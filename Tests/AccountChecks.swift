import AppKit

/// Deliberately reuse local IDs, remote IDs and text across accounts, spaces and generations.
struct AccountSample {
    let personal = SpaceKey(id: UUID(), generation: UUID())
    let work = SpaceKey(id: UUID(), generation: UUID())
    let a, b, c, other, replacement: AccountProfile
    let prompt = "再试一次\n\n    e\u{301}\0🌱"
    let first = UUID().uuidString
    let second = UUID().uuidString

    init() {
        func profile(_ space: SpaceKey, _ id: UUID, _ site: Site) -> AccountProfile {
            AccountProfile(key: ProfileKey(space: space, id: id, site: site), dataStoreID: UUID(),
                           principal: AccountPrincipal(subject: UUID(), organization: UUID()))
        }
        let shared = UUID()
        a = profile(personal, shared, .chatGPT)
        b = profile(personal, UUID(), .chatGPT)
        c = profile(personal, UUID(), .claude)
        other = profile(work, shared, .chatGPT)
        replacement = profile(SpaceKey(id: personal.id, generation: UUID()), shared, .chatGPT)
    }

    var profiles: [AccountProfile] { [a, b, c, other, replacement] }

    func row(_ profile: AccountProfile, _ id: String, _ answer: String, kept: Bool = false,
             route: ConversationRoute = .standard) -> LocalTurn {
        LocalTurn(id: id, site: profile.key.site.rawValue, conversation: "shared", prompt: prompt,
                  answer: answer, state: kept ? "kept" : "complete", origin: .account(profile.key, route))
    }

    var rows: [LocalTurn] {
        [row(a, second, "甲第二次"), row(b, second, "乙第二次", kept: true),
         row(a, first, "甲第一次", kept: true), row(b, first, "乙第一次"),
         row(c, first, "丙第一次"), row(other, first, "工作空间"), row(replacement, first, "替换代际")]
    }

    func library(extra: [LocalTurn] = []) throws -> AccountLibrary {
        let library = try AccountLibrary(profiles: profiles, sample: rows + extra)
        try library.unlock(personal, selecting: [a.key, c.key])
        return library
    }
}

func checkAccountHistory() throws {
    let fixture = AccountSample()
    let a = fixture.a, b = fixture.b, c = fixture.c
    let extra = fixture.row(a, UUID().uuidString, "独立路由", route: .chatGPTUC)
    let library = try fixture.library(extra: [extra])
    let model = Workbench(isolated: library)
    defer { model.close() }
    let first = fixture.rows[2], other = fixture.rows[3], crossSite = fixture.rows[4]
    try require(model.history.threads.count == 3 && model.history.threads.first?.turns == [first, fixture.rows[0]] &&
                model.history.threads.last?.turns == [extra] && model.history.position(of: other) == nil,
                "I01 group by owner, generation, route and remote ID before rendering")
    model.query = "再试一次"
    try require(model.hits.map(\.id) == [fixture.rows[0].reference, first.reference, crossSite.reference, extra.reference] &&
                Set(model.hits.map(\.id)).count == 4 && model.hits.allSatisfy { $0.turn.prompt.utf8.elementsEqual(fixture.prompt.utf8) },
                "I01 independent submissions preserve exact bytes including whitespace, NUL, emoji and combining characters")
    model.savedOnly = true
    try require(model.hits.map(\.id) == [first.reference], "I01 saved-only counts exclude all inactive owners")
    model.unmark(first)
    model.toggleComparison(crossSite)
    model.toggleComparison(fixture.rows[0])
    try library.select(b.key)
    model.keep(first.updating(answer: first.answer, state: "complete"))
    model.toggleComparison(fixture.rows[0])
    model.focus(first)
    try require(model.history.rows == [fixture.rows[1], other, crossSite] && model.hits.map(\.id) == [fixture.rows[1].reference] &&
                model.returnedTurn == nil && model.comparison.turns(in: model.history) == [crossSite],
                "I01 switch removes A's choices, preserves C, rejects stale selection and focus on B")
    model.keep(other)
    try require(model.hits.count == 2, "I01 B can keep a different answer with the same local ID")
    try library.select(a.key)
    try require(model.hits.isEmpty && model.history.rows[1].answer == first.answer,
                "I01 unmarking A preserves its answer independently of B")
    try require((try? library.unlock(fixture.personal, selecting: [a.key, b.key])) == nil &&
                (try? library.select(fixture.other.key)) == nil, "I01 reject two selected accounts per site and cross-space selection")
    try require(model.history.rows.isEmpty && model.hits.isEmpty, "I04 failed space change does not fall back to a previously unlocked space")
    try require(History(fixture.rows).rows.isEmpty, "I01 unscoped history cannot reveal bound records")
    let duplicate = AccountProfile(key: b.key, dataStoreID: a.dataStoreID, principal: b.principal)
    let reserved = AccountProfile(key: b.key, dataStoreID: Site.chatGPT.profileID, principal: b.principal)
    try require((try? AccountLibrary(profiles: [a, duplicate])) == nil &&
                (try? AccountLibrary(profiles: [reserved])) == nil,
                "I01 profiles cannot share an environment or reuse a fixed development UUID")
    try library.unlock(fixture.replacement.key.space, selecting: [fixture.replacement.key])
    try require(model.history.rows == [fixture.rows[6]], "I04 a different generation with the same IDs is a different snapshot")
    library.lock()
    try require(model.history.rows.isEmpty && model.hits.isEmpty && model.comparison.ids.isEmpty &&
                (try? library.select(c.key)) == nil, "I04 locked space exposes no content and cannot select a profile")
}

/// Let a completed query or asynchronous receipt arrive after an explicit state change.
final class HeldResult {
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var released = false
    private(set) var resumed = false

    func holdFirst() async {
        guard continuation == nil, !released else { return }
        await withCheckedContinuation { continuation = $0 }
        resumed = true
    }

    func waitUntilHeld() async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while continuation == nil && .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        guard continuation != nil else { throw NSError(domain: "Expected a suspended result", code: 1) }
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}

func checkAccountSearch() async throws {
    let f = AccountSample()
    let extra = (0..<150).map { f.row(f.a, UUID().uuidString, "甲的私有摘要 \($0)") }
    let library = try f.library(extra: extra)
    let gate = HeldResult()
    let model = Workbench(isolated: library, beforePublication: gate.holdFirst)
    defer { gate.release(); model.close() }
    model.query = "再试一次"
    try await gate.waitUntilHeld()
    try library.select(f.b.key)
    try require(model.hits.count == 3 && !model.searching && model.selected == nil &&
                model.history.rows.allSatisfy { $0.answer?.contains("甲") == false },
                "I02 replacing the visible set clears a completed but unpublished A search")
    gate.release()
    let deadline = ContinuousClock.now + .seconds(3)
    while !gate.resumed && .now < deadline { await Task.yield() }
    try require(gate.resumed, "I02 the stale search was actually resumed after revocation")
    try require(model.hits.map(\.turn.answer) == ["乙第二次", "乙第一次", "丙第一次"] &&
                model.hits.allSatisfy { $0.excerpt?.contains("甲") != true && !$0.thread.title.contains("甲") },
                "I02 late A cannot publish a count, row, excerpt or focus in B, and C remains visible")
    model.scope = .answer
    model.query = "甲"
    try require(model.hits.isEmpty && !model.searching, "I02 a hidden answer is not searchable by its private keyword")
    model.query = "丙"
    try require(model.hits.map(\.id) == [f.rows[4].reference], "I02 a different selected site stays searchable")
}

func checkSpaceChange() async throws {
    let f = AccountSample()
    let library = try f.library()
    let model = Workbench(isolated: library)
    defer { model.close() }
    let a = f.rows[2]
    model.toggleComparison(a)
    model.toggleComparison(f.rows[4])
    model.page = .rehearsal
    model.trial.targets = [.chatGPT, .claude]
    model.trial.prepare()
    model.trial.start()
    let deadline = ContinuousClock.now + .seconds(5)
    while model.trial.outcomes[.chatGPT] == .running && .now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    model.trial.choose(.chatGPT)
    model.trial.follow(.chatGPT)
    let branch = model.trial.current
    branch.draft = "本次不应带走"
    branch.prepare()
    model.query = "甲"
    model.select(a.reference)
    model.redirect = a.key
    model.shouldFocusSearch = true
    try require(model.comparison.ids.count == 2 && model.trial.adopted == .chatGPT && branch.phase == .preview,
                "I04 set up actual comparison choices, adoption and an unconfirmed follow-up")
    let oldComparison = model.comparison
    try library.unlock(f.work, selecting: [f.other.key])
    model.toggleComparison(a)
    model.focus(a)
    model.unmark(a)
    try require(model.page == .history && model.query.isEmpty && !model.shouldFocusSearch &&
                model.selected == nil && model.returnedTurn == nil && model.redirect == nil &&
                model.comparison.ids.isEmpty && oldComparison.turns(in: model.history).isEmpty &&
                model.trial.request == nil && model.trial.adopted == nil && model.trial.outcomes.isEmpty &&
                branch.parentExcerpt == nil && branch.draft.isEmpty && branch.request == nil &&
                model.history.rows == [f.rows[5]], "I04 switch clears drafts, adopted answer, branch, redirects and local references")
    try await Task.sleep(for: .milliseconds(600))
    try require(model.trial.outcomes.isEmpty && model.history.rows == [f.rows[5]], "I04 no old delivery appears after space switch")
}

func checkUnlinkedHistory() throws {
    let f = AccountSample()
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let url = dir.appending(path: "Records.sqlite")
    let store = try RecordStore.create(at: url)
    let bound = f.rows[0]
    let raw = LocalTurn(id: bound.id, site: bound.site, conversation: bound.conversation, prompt: bound.prompt,
                        answer: bound.answer, state: bound.state)
    try store.save(raw)
    let copy = try RecordStore(url: url).list()
    try require(copy == [raw] && copy[0].origin == .unlinked && (try? AccountLibrary(profiles: f.profiles, sample: copy)) == nil,
                "I05 re-opened legacy rows have unknown ownership and cannot seed a bound store")
    try require((try? store.save(bound)) == nil && (try? store.keep(bound)) == nil &&
                (try? store.unmark(f.rows[2])) == nil && (try? store.list()) == copy,
                "I05 no legacy SQLite entry point can strip ownership before writing")
    let prompt = LocalTurn(id: UUID().uuidString, site: raw.site, conversation: raw.conversation,
                           prompt: raw.prompt, answer: nil, state: "question")
    try store.save(prompt)
    let forged = prompt.updating(answer: "未经复核的补写", state: "complete")
    try require((try? store.keep(forged)) == nil && (try? store.list().first) == prompt,
                "I07 ordinary bookmark actions cannot attach text to a prompt-only row")
    let bookmarked = try store.keep(raw)
    try store.unmark(bookmarked)
    try require((try? store.list()) == [prompt, raw], "I01 local bookmarking still round trips stored text")
}

func checkScopedCopy() throws {
    let f = AccountSample()
    let library = try f.library()
    let model = Workbench(isolated: library)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally(); model.close() }
    let row = f.rows[0]
    try require(model.copy(.question, of: row, to: clipboard) &&
                clipboard.string(forType: .string)?.utf8.elementsEqual(row.prompt.utf8) == true,
                "I01 isolated pasteboard preserves original question bytes, including NUL")
    try require(model.copy(.answer, of: row, to: clipboard) && clipboard.string(forType: .string) == row.answer,
                "I01 copy-answer selects the retained reply only")
    try library.select(f.b.key)
    try require(!model.copy(.question, of: row, to: clipboard) && clipboard.string(forType: .string) == row.answer,
                "I02 stale clipboard actions cannot write or clear a user's previous selection")
    library.lock()
    try require(!model.copy(.answer, of: f.rows[1], to: clipboard),
                "I04 a locked space cannot copy a prior row from a context menu")
}
