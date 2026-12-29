import Foundation
import Observation

/// The app uses in-memory examples. The validation executable injects only
/// its own loopback pages to exercise the same targeting and retry rules.
@MainActor @Observable
final class Rehearsal {
    enum Phase { case draft, preview, results }
    enum Outcome: Equatable {
        case running, stopped, failed, unconfirmed, answered(String)
    }

    enum Scenario: String, CaseIterable {
        case normal = "正常"
        case failed = "未送达"
        case unconfirmed = "结果未确认"
    }

    struct Request: Identifiable, Equatable {
        let id: UUID
        let question: String
        let targets: [Site]
        let parent: Site?
        let scenario: Scenario
    }

    struct Attempt: Identifiable {
        let id = UUID()
        let request: Request
        let site: Site
        let scenario: Scenario
    }

    typealias Receiver = @MainActor (Attempt) async -> Outcome
    private let receive: Receiver

    init(receive: @escaping Receiver = Rehearsal.simulate) {
        self.receive = receive
    }

    static let example = "海边有一家周末才营业的小书店。请为它取一个名字，再用两句话解释这个名字。"
    var draft = example
    private(set) var availableSites = Site.allCases
    var targets = Set(Site.allCases)
    var scenario: Scenario = .failed
    private var retired = false
    private(set) var phase: Phase = .draft
    private(set) var request: Request?
    private(set) var outcomes: [Site: Outcome] = [:]
    private(set) var adopted: Site?
    private(set) var parent: Site?
    private(set) var parentExcerpt: String?
    @ObservationIgnored private var jobs: [Site: Task<Void, Never>] = [:]

    var canPreview: Bool {
        !retired && targets.isSubset(of: availableSites) && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            (parent.map { targets == [$0] } ?? (targets.count >= 2))
    }

    func prepare() {
        guard phase == .draft, canPreview else { return }
        request = Request(id: UUID(), question: draft, targets: Site.allCases.filter(targets.contains),
                          parent: parent, scenario: parent == nil ? scenario : .normal)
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
            launch(site, request: request, scenario: site == request.targets.last ? request.scenario : .normal)
        }
    }

    private func launch(_ site: Site, request: Request, scenario: Scenario) {
        outcomes[site] = .running
        let attempt = Attempt(request: request, site: site, scenario: scenario)
        jobs[site] = Task { [weak self, receive] in
            guard !Task.isCancelled else { return }
            let result = await receive(attempt)
            guard !Task.isCancelled, let self, self.request?.id == request.id, self.outcomes[site] == .running else { return }
            self.outcomes[site] = result
            self.jobs[site] = nil
        }
    }

    private static func simulate(_ attempt: Attempt) async -> Outcome {
        let delay = switch attempt.site {
        case .chatGPT: 640
        case .claude: 1120
        case .deepSeek: 1640
        }
        do { try await Task.sleep(for: .milliseconds(delay)) } catch { return .stopped }
        switch attempt.scenario {
        case .normal: return .answered(sample(attempt.site, request: attempt.request))
        case .failed: return .failed
        case .unconfirmed: return .unconfirmed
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
        launch(site, request: request, scenario: .normal)
    }

    func choose(_ site: Site) {
        guard case .answered = outcomes[site] else { return }
        adopted = site
    }

    func label(for site: Site) -> String {
        let status = switch outcomes[site] {
        case .running: "进行中"
        case .failed: "未送达"
        case .unconfirmed: "未确认"
        case .stopped: "已停止"
        case .answered: adopted == site ? "已选用" : "已完成"
        case nil: "等待中"
        }
        return site.rawValue + " · " + status
    }

    private var followUps: [Site: Rehearsal] = [:]
    private var activeBranch: Site?

    var current: Rehearsal { activeBranch.flatMap { followUps[$0] } ?? self }

    func follow(_ site: Site) {
        guard parent == nil, case .answered(let reply) = outcomes[site] else { return }
        if followUps[site] == nil {
            let next = Rehearsal(receive: receive)
            next.parent = site
            next.parentExcerpt = String(reply.prefix(160))
            next.targets = [site]
            next.draft = ""
            followUps[site] = next
        }
        activeBranch = site
    }

    func backToGroup() { activeBranch = nil }

    var visibleTargets: [Site] { request?.targets.filter { outcomes[$0] != nil } ?? [] }

    /// A pending group must be confirmed again. After confirmation, only withdraw the
    /// affected column. Other attempts retain their original request and may finish.
    func revoke(_ site: Site) {
        guard let request else {
            if targets.contains(site) { reset() }
            return
        }
        guard request.targets.contains(site) else { return }
        guard phase == .results else { reset(); return }
        jobs.removeValue(forKey: site)?.cancel()
        outcomes[site] = nil
        if adopted == site { adopted = nil }
        if activeBranch == site { activeBranch = nil }
        followUps.removeValue(forKey: site)?.retire()
        if outcomes.isEmpty { reset() }
    }

    private func retire() {
        reset()
        retired = true
        parentExcerpt = nil
    }

    func restrict(to sites: [Site]) {
        availableSites = sites
        reset()
    }

    func reset() {
        for job in jobs.values { job.cancel() }
        for branch in followUps.values { branch.retire() }
        jobs.removeAll()
        outcomes.removeAll()
        followUps.removeAll()
        activeBranch = nil
        request = nil
        adopted = nil
        targets = parent.map { [$0] } ?? Set(availableSites)
        draft = parent == nil ? Self.example : ""
        phase = .draft
    }

    #if PREVIEW
    func showExampleFailure(unknown: Bool = false) {
        reset()
        prepare()
        guard let request else { return }
        phase = .results
        for site in request.targets {
            outcomes[site] = site == .deepSeek ? (unknown ? .unconfirmed : .failed) : .answered(Self.sample(site, request: request))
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
