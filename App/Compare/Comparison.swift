import Foundation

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
