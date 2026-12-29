import Foundation
import Observation

/// Session-only, bound to the synthetic library. The book owns references and the
/// user's own notes, never an independent transcript or a database relationship.
@MainActor @Observable
final class Recap {
    /// Dates in the bookshop example specify a month and day, not a reliable year or time.
    struct Day: Equatable {
        let month: Int
        let day: Int
        var label: String { "\(month) 月 \(day) 日" }
        fileprivate var order: Int { month * 100 + day }
    }

    enum AnswerState { case question, unconfirmed, partial, complete, removed }

    /// A transient projection for one render. In mine-only mode neither reply text
    /// nor reply state is present, including in accessibility labels and menus.
    struct Entry: Identifiable {
        let id: TurnReference
        let number: Int
        let day: Day?
        let prompt: String
        let answer: String?
        let state: AnswerState?
        var site: String { id.conversation.site }
    }

    struct Edit: Identifiable, Equatable {
        let id = UUID()
    }

    private var owners: [ProfileKey] = []
    private var references: [TurnReference] = []
    private var dates: [TurnReference: Day] = [:]
    private var notes: [[ProfileKey]: String] = [:]
    private(set) var title = "我的回顾"
    private(set) var edit = Edit()
    var mineOnly = false

    var available: Bool { !owners.isEmpty }
    var note: String { available ? notes[owners] ?? "" : "" }

    func select(_ next: [ProfileKey], resetting: Bool) {
        if resetting || next.first?.space != owners.first?.space || next.isEmpty {
            references.removeAll()
            dates.removeAll()
            notes.removeAll()
            title = "我的回顾"
        }
        owners = next
        mineOnly = false
        edit = Edit()
    }

    func contains(_ reference: TurnReference) -> Bool {
        allowed(reference) && references.contains(reference)
    }

    private func allowed(_ reference: TurnReference) -> Bool {
        guard case let .account(key, _) = reference.conversation.origin else { return false }
        return owners.contains(key) && key.site.rawValue == reference.conversation.site
    }

    func toggle(_ turn: LocalTurn, in history: History) {
        let id = turn.reference
        guard allowed(id), history.contains(turn) else { return }
        if let index = references.firstIndex(of: id) { references.remove(at: index) }
        else { references.append(id) }
    }

    func entries(in history: History) -> [Entry] {
        references.compactMap { id -> Entry? in
            guard allowed(id), let turn = history.turn(id), let number = history.position(of: turn) else { return nil }
            let state: AnswerState = switch turn.state {
            case "complete", "kept": .complete
            case "partial": .partial
            case "question": .question
            case "removed": .removed
            default: .unconfirmed
            }
            return Entry(id: id, number: number, day: dates[id], prompt: turn.prompt,
                         answer: mineOnly ? nil : turn.answer, state: mineOnly ? nil : state)
        }.sorted { ($0.day?.order ?? .max) < ($1.day?.order ?? .max) }
    }

    @discardableResult
    func confirm(_ text: String, editing draft: Edit) -> Bool {
        guard available, draft == edit else { return false }
        notes[owners] = text
        edit = Edit()
        return true
    }

    func setExample(title: String, dates: [TurnReference: Day], note: String) {
        guard available else { return }
        self.title = title
        self.dates = dates.filter { allowed($0.key) }
        confirm(note, editing: edit)
    }

    func day(_ reference: TurnReference) -> Day? {
        allowed(reference) ? dates[reference] : nil
    }
}

extension Workbench {
    var recapEntries: [Recap.Entry] { recap.entries(in: history) }

    func toggleRecap(_ turn: LocalTurn) {
        recap.toggle(turn, in: history)
    }

    func showRecap() {
        guard recap.available else { return }
        recapAnchor = recapReturn
        recapReturn = nil
        page = .recap
    }

    func followReference(_ id: TurnReference) {
        guard recap.contains(id), let turn = history.turn(id) else { return }
        focus(turn)
        recapReturn = id
    }
}
