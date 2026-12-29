import Observation
import Foundation

/// Settings and source popovers edit the same rule. A draft is inert and
/// cannot be confirmed against a different owner, document or pause cycle.
@MainActor @Observable
final class RecordingRule {
    enum Block: Equatable {
        case identity, write, document, unavailable, trash

        var message: String {
            switch self {
            case .trash: "这段会话在本机废纸篓中。恢复后可重新开启记录。"
            case .identity: "身份已变化。已停止记录，请核实账号后重新授权。"
            case .write: "未能写入或确认记录。已停止保存，请检查资料库后单独重试。"
            case .document: "页面已变化。请重新确认当前测试会话和保存范围。"
            case .unavailable: "资料库不可用。请先检查原位置和访问权限。"
            }
        }
    }

    struct Edit: Equatable, Identifiable {
        let site: Site
        let id: UUID
        let choice: Retention
    }

    let site: Site
    let profile: ProfileKey?
    let profileName: String
    private weak var center: RecordingCenter?
    private(set) weak var tab: BrowserTab?
    private(set) var choice: Retention = .off
    private(set) var paused = false
    private(set) var block: Block?
    private var epoch = UUID()

    init(_ site: Site, profile: ProfileKey?, name: String, center: RecordingCenter) {
        self.site = site
        self.profile = profile
        self.profileName = name
        self.center = center
    }

    var edit: Edit { Edit(site: site, id: epoch, choice: choice) }
    var globalPause: Bool { center?.paused == true }
    var effective: Retention { tab?.scope ?? .off }
    private var current: Bool { center?[site] === self }
    var canChoose: Bool {
        current && center?.available == true && block != .identity && block != .trash && tab?.canObserve != false
    }
    var authorized: Bool {
        guard current, block == nil, !paused, choice != .off, center?.available == true else { return false }
        if let tab { return tab.canObserve }
        return profile != nil
    }

    var label: String {
        if !current || block == .identity { return "身份待确认" }
        if block == .unavailable || center?.available == false { return "仅浏览" }
        if block == .trash { return "在废纸篓" }
        if block == .write { return "保存失败" }
        if block == .document { return "待确认" }
        if choice == .off { return choice.shortName }
        if paused { return "已暂停" }
        if globalPause { return "全局暂停" }
        if tab != nil && !authorized { return "仅浏览" }
        if tab != nil && effective == .off { return "尚未开启" }
        return choice.shortName
    }

    var symbol: String {
        if block != nil || center?.available == false { return "exclamationmark.triangle" }
        if choice != .off && (paused || globalPause) { return "pause.circle" }
        return choice.symbol
    }

    var explanation: String? {
        if let block { return block.message }
        if center?.available == false { return Block.unavailable.message }
        if choice == .off { return nil }
        if paused { return "本站已单独暂停。已存文字保留，不补录暂停期间的问答。" }
        if globalPause { return "全部记录已暂停。官网仍可能继续生成。" }
        if !authorized { return "仅浏览。请在获准的测试页面确认范围。" }
        return nil
    }

    func attach(_ new: BrowserTab) {
        guard current, new.site == site, profile == new.sample?.context.owner else { return }
        tab = new
        new.rule = self
        if let page = new.sample, page.library.inTrash(page.context.conversation) {
            interrupt(.trash)
            return
        }
        epoch = UUID()
        if !globalPause && authorized { start() }
    }

    fileprivate func restoreChoice(_ value: Retention, paused: Bool) {
        choice = value
        self.paused = paused
        if value != .off { block = .document }
    }

    /// A previously unopened development site cannot be authorized in advance.
    /// Choosing a scope there leaves observation off pending a separate confirmation.
    @discardableResult
    func confirm(_ value: Retention, editing draft: Edit) -> Bool {
        guard current, draft == edit else { return false }
        if value == .off {
            stop()
            choice = .off
            paused = false
            if block != .identity && block != .trash { block = nil }
            return true
        }
        guard center?.available == true, !globalPause, block != .identity, block != .trash,
              tab?.isAvailable != false else { return false }
        if let tab, !tab.canObserve { return false }
        stop()
        choice = value
        block = profile == nil && tab == nil ? .document : nil
        if authorized { start() }
        return true
    }

    func pause() {
        guard current, choice != .off, !paused else { return }
        paused = true
        stop()
    }

    func resume() {
        guard current, !globalPause, paused, block == nil,
              center?.available == true, tab?.canObserve != false else { return }
        paused = false
        epoch = UUID()
        start()
    }

    func documentWillChange() {
        guard current else { return }
        if choice == .off { epoch = UUID() }
        else { interrupt(.document) }
    }

    func interrupt(_ cause: Block) {
        guard current else { return }
        if block != .identity { block = cause }
        stop()
    }

    fileprivate func stop() {
        epoch = UUID()
        tab?.stopObserving()
    }

    fileprivate func start() {
        guard !globalPause, authorized else { return }
        epoch = UUID()
        tab?.startObserving(choice)
    }
}

@MainActor @Observable
final class RecordingCenter {
    struct ResumePlan: Identifiable {
        let id: UUID
        let entries: [RecordingRule.Edit]
    }

    private var active: [Site: RecordingRule] = [:]
    private var pauseID = UUID()
    @ObservationIgnored private var inactive: [ProfileKey: (Retention, Bool)] = [:]
    private(set) var paused = false
    private(set) var available = true

    init() {
        for site in Site.allCases { bind(site, to: nil, name: "未关联账号") }
    }

    subscript(site: Site) -> RecordingRule { active[site]! }
    var all: [RecordingRule] { Site.allCases.compactMap { active[$0] } }

    func bind(_ site: Site, to profile: ProfileKey?, name: String) {
        if let previous = active[site] {
            previous.stop()
            if let key = previous.profile { inactive[key] = (previous.choice, previous.paused) }
        }
        let rule = RecordingRule(site, profile: profile, name: name, center: self)
        if let profile, let saved = inactive.removeValue(forKey: profile) {
            rule.restoreChoice(saved.0, paused: saved.1)
        }
        active[site] = rule
    }

    func setAvailable(_ value: Bool) {
        guard available != value else { return }
        available = value
        if !value {
            for rule in all where rule.choice != .off { rule.interrupt(.unavailable) }
        }
    }

    func pauseAll() {
        guard !paused else { return }
        pauseID = UUID()
        paused = true
        all.forEach { $0.stop() }
    }

    var resumePlan: ResumePlan {
        ResumePlan(id: pauseID, entries: paused ? all.filter(\.authorized).map(\.edit) : [])
    }

    func resume(_ review: ResumePlan) {
        guard paused, review.id == pauseID else { return }
        let remaining = all.filter(\.authorized)
        paused = false
        for rule in remaining {
            if review.entries.contains(rule.edit) { rule.start() }
            else { rule.pause() }
        }
    }

    func close() {
        pauseID = UUID()
        paused = false
        for site in Site.allCases { bind(site, to: nil, name: "未关联账号") }
        inactive.removeAll()
    }
}
