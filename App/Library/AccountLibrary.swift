import Foundation

/// In-memory owner for isolated profiles. There is deliberately no fallback to RecordStore.
@MainActor
final class AccountLibrary {
    enum Failure: Error { case invalidProfile, invalidRecord, stale, denied, conflict }
    enum Change { case space, profile(Site), authority(Site), records }

    private let profiles: [ProfileKey: AccountProfile]
    private var space: SpaceKey?
    private var active: [Site: ProfileKey] = [:]
    private var records: [LocalTurn]
    private var pages: [Site: PageContext] = [:]
    private var captures: [TurnReference: Submission] = [:]
    private var events: [UUID: TurnReference] = [:]
    private var revisions: [TurnReference: UInt64] = [:]
    private var cancellations: [Site: () -> Void] = [:]
    var onChange: ((Change) -> Void)?

    init(profiles: [AccountProfile], sample: [LocalTurn] = []) throws {
        var registry: [ProfileKey: AccountProfile] = [:]
        var environments = Set(Site.allCases.map(\.profileID))
        for profile in profiles {
            guard !registry.keys.contains(where: { $0.space == profile.key.space && $0.id == profile.key.id }),
                  environments.insert(profile.dataStoreID).inserted else { throw Failure.invalidProfile }
            registry[profile.key] = profile
        }
        var seen = Set<TurnReference>()
        for row in sample {
            guard case let .account(owner, route) = row.origin, registry[owner] != nil,
                  owner.site.rawValue == row.site, owner.site.conversationURL(row.conversation, route: route) != nil,
                  seen.insert(row.reference).inserted, row.validContent else { throw Failure.invalidRecord }
        }
        self.profiles = registry
        records = sample
    }

    private var scope: ReadScope { space.map { .profiles($0, active) } ?? .locked }
    var history: History { space == nil ? History([]) : History(records, scope: scope) }
    func selected(_ site: Site) -> ProfileKey? { active[site] }

    func unlock(_ target: SpaceKey, selecting owners: [ProfileKey]) throws {
        // Even an unsuccessful space transition must leave the prior grants unusable.
        revokeAll()
        var selection: [Site: ProfileKey] = [:]
        for owner in owners {
            guard profiles[owner] != nil, owner.space == target, selection[owner.site] == nil else {
                lock()
                throw Failure.invalidProfile
            }
            selection[owner.site] = owner
        }
        guard !selection.isEmpty else { lock(); throw Failure.invalidProfile }
        space = target
        active = selection
        onChange?(.space)
    }

    func lock() {
        revokeAll()
        space = nil
        active.removeAll()
        onChange?(.space)
    }

    func select(_ owner: ProfileKey) throws {
        guard owner.space == space, profiles[owner] != nil else { throw Failure.invalidProfile }
        guard active[owner.site] != owner else { return }
        revoke(owner.site)
        active[owner.site] = owner
        onChange?(.profile(owner.site))
    }

    func mark(_ row: LocalTurn, kept: Bool) throws {
        guard scope.includes(row.key), row.answer != nil, row.state == (kept ? "complete" : "kept"),
              let index = records.firstIndex(of: row) else { throw Failure.stale }
        records[index] = row.updating(answer: row.answer, state: kept ? "kept" : "complete")
        onChange?(.records)
    }

    // The native host issues each context. A fresh nonce, even on a round trip to the same
    // profile, URL or policy, makes a previously captured value permanently stale.
    struct PageContext: Equatable {
        let owner: ProfileKey
        let environment: UUID
        let viewID: UUID
        fileprivate(set) var document = UUID()
        fileprivate(set) var bindingEpoch = UUID()
        fileprivate(set) var policyEpoch = UUID()
        fileprivate(set) var policy: Retention = .off
        fileprivate(set) var identity: IdentityStatus
        fileprivate(set) var conversation: ConversationKey
    }

    func attach(_ owner: ProfileKey, environment: UUID, at url: URL,
                evidence: AccountPrincipal?) throws -> PageContext {
        guard let profile = profiles[owner], profile.dataStoreID == environment,
              active[owner.site] == owner, owner.space == space else { throw Failure.invalidProfile }
        revoke(owner.site)
        guard let key = key(owner, url) else {
            onChange?(.authority(owner.site))
            throw Failure.denied
        }
        let context = PageContext(owner: owner, environment: environment, viewID: UUID(),
                                  identity: status(profile, evidence), conversation: key)
        pages[owner.site] = context
        onChange?(.authority(owner.site))
        return context
    }

    func navigate(_ old: PageContext, to url: URL) throws -> PageContext {
        guard pages[old.owner.site] == old else { throw Failure.stale }
        guard let next = key(old.owner, url) else {
            revoke(old.owner.site)
            onChange?(.authority(old.owner.site))
            throw Failure.denied
        }
        var page = old
        page.document = UUID()
        page.conversation = next
        page.identity = .unknown
        page.policy = .off
        page.policyEpoch = UUID()
        return install(page)
    }

    func identify(_ old: PageContext, evidence: AccountPrincipal?) throws -> PageContext {
        guard pages[old.owner.site] == old, let profile = profiles[old.owner] else { throw Failure.stale }
        var page = old
        page.bindingEpoch = UUID()
        page.identity = status(profile, evidence)
        page.policy = .off
        page.policyEpoch = UUID()
        return install(page)
    }

    func authorize(_ policy: Retention, on old: PageContext) throws -> PageContext {
        guard isCurrent(old) else { throw Failure.denied }
        guard old.policy != policy else { return old }
        var page = old
        page.policy = policy
        page.policyEpoch = UUID()
        return install(page)
    }

    private func status(_ profile: AccountProfile, _ evidence: AccountPrincipal?) -> IdentityStatus {
        guard let evidence else { return .unknown }
        return profile.principal == evidence ? .verified : .changed
    }

    private func key(_ owner: ProfileKey, _ url: URL) -> ConversationKey? {
        guard owner.site.permits(url) else { return nil }
        let route: ConversationRoute = url.path.hasPrefix("/uc/") ? .chatGPTUC : .standard
        return ConversationKey(site: owner.site.rawValue, remote: url.lastPathComponent, origin: .account(owner, route))
    }

    private func install(_ page: PageContext) -> PageContext {
        let site = page.owner.site
        revoke(site)
        pages[site] = page
        onChange?(.authority(site))
        return page
    }

    func isCurrent(_ page: PageContext) -> Bool {
        page.identity == .verified && scope.includes(page.conversation) && pages[page.owner.site] == page
    }

    func status(for site: Site) -> IdentityStatus? { pages[site]?.identity }

    func observe(_ page: PageContext, cancel: @escaping () -> Void) throws {
        guard isCurrent(page), page.policy != .off, cancellations[page.owner.site] == nil else { throw Failure.denied }
        cancellations[page.owner.site] = cancel
    }

    func detach(_ site: Site, viewID: UUID) {
        guard pages[site]?.viewID == viewID else { return }
        revoke(site)
        onChange?(.authority(site))
    }

    private func revoke(_ site: Site) {
        pages[site] = nil
        cancellations.removeValue(forKey: site)?()
    }

    private func revokeAll() {
        for site in Site.allCases { revoke(site) }
    }

    /// No observation permission is implied by browsing or by a successful local query.
    func comparisonRows(in page: PageContext) throws -> [LocalTurn] {
        guard isCurrent(page) else { throw Failure.denied }
        return records.filter { $0.key == page.conversation }
    }

    func destination(_ conversation: ConversationKey, on page: PageContext) -> URL? {
        guard isCurrent(page), case let .account(owner, route) = conversation.origin,
              owner == page.owner, scope.includes(conversation), records.contains(where: { $0.key == conversation })
        else { return nil }
        return owner.site.conversationURL(conversation.remote, route: route)
    }
}

extension AccountLibrary {
    struct Submission: Equatable {
        let page: PageContext
        let eventID: UUID
        let turn: TurnReference
        let answerVersion = UUID()
    }

    /// Save a confirmed new question once, independently of any matching text or remote ID.
    func submit(_ prompt: String, eventID: UUID, on page: PageContext, localID: UUID = UUID()) throws -> Submission {
        guard isCurrent(page), page.policy != .off, !prompt.isEmpty, prompt.utf8.count <= 1_000_000 else {
            throw Failure.denied
        }
        if let existing = events[eventID] {
            guard let ticket = captures[existing], ticket.page == page,
                  let row = records.first(where: { $0.reference == existing }),
                  row.prompt.utf8.elementsEqual(prompt.utf8) else { throw Failure.conflict }
            return ticket
        }
        let key = page.conversation
        let row = LocalTurn(id: localID.uuidString, site: key.site, conversation: key.remote, prompt: prompt,
                            answer: nil, state: page.policy == .full ? "pending" : "question", origin: key.origin)
        guard !records.contains(where: { $0.reference == row.reference }) else { throw Failure.conflict }
        let ticket = Submission(page: page, eventID: eventID, turn: row.reference)
        records.insert(row, at: 0)
        captures[row.reference] = ticket
        events[eventID] = row.reference
        onChange?(.records)
        return ticket
    }

    /// The owner serializes policy revocation with the final write, without suspending in between.
    func receive(_ answer: String, complete: Bool, revision: UInt64, for ticket: Submission) throws {
        guard ticket.page.policy == .full, revision > revisions[ticket.turn, default: 0] else { throw Failure.denied }
        let index = try writableIndex(ticket, answer: answer)
        let row = records[index]
        guard row.state == "pending" || row.state == "partial",
              (row.answer?.utf8.count ?? 0) <= answer.utf8.count else { throw Failure.conflict }
        records[index] = row.updating(answer: answer, state: complete ? "complete" : "partial")
        revisions[ticket.turn] = revision
        onChange?(.records)
    }

    /// Only the native selection path calls this after re-checking the page and the exact bytes.
    func keepSelection(_ selection: ConfirmedSelection, for ticket: Submission) throws -> LocalTurn {
        let completed = selection.turn
        guard ticket.page.policy == .curated, completed.state == "complete",
              completed.reference == ticket.turn, let answer = completed.answer else { throw Failure.denied }
        let index = try writableIndex(ticket, answer: answer)
        let row = records[index]
        guard row.state == "question", row.prompt.utf8.elementsEqual(completed.prompt.utf8) else {
            throw Failure.conflict
        }
        let kept = row.updating(answer: answer, state: "kept")
        records[index] = kept
        onChange?(.records)
        return kept
    }

    private func writableIndex(_ ticket: Submission, answer: String) throws -> Int {
        guard isCurrent(ticket.page), captures[ticket.turn] == ticket,
              ticket.turn.conversation == ticket.page.conversation,
              !answer.isEmpty, answer.utf8.count <= 4_000_000,
              let index = records.firstIndex(where: { $0.reference == ticket.turn }) else { throw Failure.stale }
        return index
    }
}
