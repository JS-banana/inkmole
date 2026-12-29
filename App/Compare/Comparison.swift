import Foundation

/// User-chosen references to retained turns. Similar words never create a group by themselves.
struct Comparison {
    private(set) var ids: [TurnReference] = []

    mutating func toggle(_ turn: LocalTurn) {
        if ids.contains(turn.reference) { ids.removeAll { $0 == turn.reference } }
        else if ids.count < 3 && turn.answer != nil { ids.append(turn.reference) }
    }

    func turns(in history: History) -> [LocalTurn] {
        ids.compactMap { id in history.rows.first { $0.reference == id && $0.answer != nil } }
    }

    mutating func reconcile(with history: History) {
        ids = turns(in: history).map(\.reference)
    }

    static func sharedQuestion(_ turns: [LocalTurn]) -> String? {
        guard let first = turns.first, turns.count > 1,
              turns.allSatisfy({ $0.prompt.utf8.elementsEqual(first.prompt.utf8) }) else { return nil }
        return first.prompt
    }
}

/// When three columns do not fit, keep a reference on the left and switch the right one.
nonisolated struct ComparisonPair<Key: Hashable & Sendable>: Sendable {
    private var pinned: Key?
    private var peer: Key?

    func columns(_ keys: [Key], width: CGFloat) -> [Key] {
        guard keys.count == 2 || (keys.count == 3 && width < 3 * 328) else { return keys }
        let left = pinned.flatMap { keys.contains($0) ? $0 : nil } ?? keys[0]
        let right = peer.flatMap { $0 != left && keys.contains($0) ? $0 : nil }
        return [left, right ?? (keys[0] == left ? keys[1] : keys[0])]
    }

    mutating func pin(_ key: Key, in keys: [Key]) {
        guard keys.count == 3, keys.contains(key) else { return }
        let old = columns(keys, width: 0)
        pinned = key
        peer = key == old[1] ? old[0] : old[1]
    }

    mutating func show(_ key: Key, in keys: [Key]) {
        guard keys.count == 3, keys.contains(key), columns(keys, width: 0).first != key else { return }
        peer = key
    }

    mutating func reconcile(_ keys: [Key]) {
        if let pinned, !keys.contains(pinned) { self.pinned = nil }
        if let peer, !keys.contains(peer) { self.peer = nil }
    }
}
