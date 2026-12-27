import Foundation
import Observation

/// User-chosen references to retained turns. Similar words never create a group by themselves.
struct Comparison {
    private(set) var ids: [String] = []

    mutating func toggle(_ turn: LocalTurn) {
        if ids.contains(turn.id) { ids.removeAll { $0 == turn.id } }
        else if ids.count < 3 && turn.answer != nil { ids.append(turn.id) }
    }

    func turns(in history: History) -> [LocalTurn] {
        ids.compactMap { id in history.rows.first { $0.id == id } }
    }

    static func sharedQuestion(_ turns: [LocalTurn]) -> String? {
        guard let first = turns.first, turns.count > 1,
              turns.allSatisfy({ $0.prompt.utf8.elementsEqual(first.prompt.utf8) }) else { return nil }
        return first.prompt
    }
}

/// An interactive, network-free rehearsal. This target has no provider credentials or send bridge.
@MainActor @Observable
final class Rehearsal {
    enum Phase { case draft, preview, results }
    enum Outcome: Equatable {
        case running, stopped, failed, answered(String)
    }

    struct Request: Identifiable, Equatable {
        let id: UUID
        let question: String
        let targets: [Site]
        let parent: Site?
    }

    static let example = "海边有一家周末才营业的小书店。请为它取一个名字，再用两句话解释这个名字。"
    var draft = example
    var targets = Set(Site.allCases)
    var demonstrateFailure = true
    private(set) var phase: Phase = .draft
    private(set) var request: Request?
    private(set) var outcomes: [Site: Outcome] = [:]
    private(set) var adopted: Site?
    private(set) var parent: Site?
    @ObservationIgnored private var jobs: [Site: Task<Void, Never>] = [:]

    var canPreview: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            (parent.map { targets == [$0] } ?? (targets.count >= 2))
    }

    func prepare() {
        guard phase == .draft, canPreview else { return }
        request = Request(id: UUID(), question: draft, targets: Site.allCases.filter(targets.contains), parent: parent)
        phase = .preview
    }

    func edit() {
        guard phase == .preview else { return }
        request = nil
        phase = .draft
    }

    func start() {
        guard phase == .preview, let request else { return }
        phase = .results
        for site in request.targets {
            launch(site, request: request, fail: demonstrateFailure && request.targets.count > 1 && site == request.targets.last)
        }
    }

    private func launch(_ site: Site, request: Request, fail: Bool) {
        outcomes[site] = .running
        jobs[site] = Task { [weak self] in
            let delay = switch site {
            case .chatGPT: 640
            case .claude: 1120
            case .deepSeek: 1640
            }
            do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
            guard let self, self.request?.id == request.id, self.outcomes[site] == .running else { return }
            self.outcomes[site] = fail ? .failed : .answered(Self.sample(site, request: request))
            self.jobs[site] = nil
        }
    }

    func stop(_ site: Site) {
        guard outcomes[site] == .running else { return }
        jobs.removeValue(forKey: site)?.cancel()
        outcomes[site] = .stopped
    }

    func retry(_ site: Site) {
        guard phase == .results, let request, request.targets.contains(site),
              outcomes[site] == .failed || outcomes[site] == .stopped else { return }
        launch(site, request: request, fail: false)
    }

    func choose(_ site: Site) {
        guard case .answered = outcomes[site] else { return }
        adopted = site
    }

    private var followUps: [Site: Rehearsal] = [:]
    private var activeBranch: Site?

    var current: Rehearsal { activeBranch.flatMap { followUps[$0] } ?? self }

    func follow(_ site: Site) {
        guard parent == nil, case .answered = outcomes[site] else { return }
        if followUps[site] == nil {
            let next = Rehearsal()
            next.parent = site
            next.targets = [site]
            next.draft = ""
            followUps[site] = next
        }
        activeBranch = site
    }

    func backToGroup() { activeBranch = nil }

    func reset() {
        for job in jobs.values { job.cancel() }
        for branch in followUps.values { branch.reset() }
        jobs.removeAll()
        outcomes.removeAll()
        followUps.removeAll()
        activeBranch = nil
        request = nil
        adopted = nil
        targets = parent.map { [$0] } ?? Set(Site.allCases)
        draft = parent == nil ? Self.example : ""
        phase = .draft
    }

    #if PREVIEW
    func showExampleFailure() {
        reset()
        prepare()
        guard let request else { return }
        phase = .results
        for site in request.targets {
            outcomes[site] = site == .deepSeek ? .failed : .answered(Self.sample(site, request: request))
        }
    }
    #endif

    private static func sample(_ site: Site, request: Request) -> String {
        // Don't invent a generated response to someone's own text.
        guard request.question == example, request.parent == nil else {
            return "本机已收到 \(request.question.utf8.count) 字节的提问。演练不会调用模型，正文仅在本窗口中显示。"
        }
        switch site {
        case .chatGPT:
            return "潮汐书屋\n\n潮水有自己的时间表，这家小店也是。每逢周末，书和人一起回到海边。"
        case .claude:
            return "星期六的灯塔\n\n把一周里最松弛的那一天写进店名。远处的灯指引船靠岸，近处的灯留给晚归的读者。"
        case .deepSeek:
            return "浪间一页\n\n海浪翻过沙滩，就像手指翻过纸页。名字很短，印在书签或门楣上都合适。"
        }
    }
}
