import Foundation

/// An in-memory visibility ledger. The only copy of retained text belongs to
/// AccountLibrary. There are no file paths, titles or snippets in these tickets.
enum RemovalTarget: Hashable {
    case answer(TurnReference)
    case conversation(ConversationKey)

    var key: ConversationKey {
        switch self {
        case .answer(let reference): reference.conversation
        case .conversation(let key): key
        }
    }
}

struct RemovalRequest: Identifiable {
    let id = UUID()
    let target: RemovalTarget
    let revision: UUID
    let count: Int
}

struct TrashItem: Identifiable {
    let id: UUID
    let target: RemovalTarget
    let revision: UUID
    let count: Int
}

struct Trash {
    private var items: [RemovalRequest] = []
    private var hidden: Set<ConversationKey> = []
    private var answers: Set<TurnReference> = []

    func hides(_ key: ConversationKey) -> Bool { hidden.contains(key) }
    func hides(_ turn: TurnReference) -> Bool { hides(turn.conversation) || answers.contains(turn) }

    func project(_ rows: [LocalTurn]) -> [LocalTurn] {
        if items.isEmpty { return rows }
        return rows.compactMap { row in
            if hidden.contains(row.key) { return nil }
            if answers.contains(row.reference) { return row.updating(answer: nil, state: "removed") }
            return row
        }
    }

    func visible(in scope: ReadScope, revision: UUID) -> [TrashItem] {
        items.reversed().compactMap { record in
            guard scope.includes(record.target.key) else { return nil }
            if case .answer(let reference) = record.target, hidden.contains(reference.conversation) { return nil }
            return TrashItem(id: record.id, target: record.target, revision: revision, count: record.count)
        }
    }

    mutating func insert(_ request: RemovalRequest) {
        switch request.target {
        case .answer(let id): answers.insert(id)
        case .conversation(let key): hidden.insert(key)
        }
        items.append(request)
    }

    mutating func restore(_ item: TrashItem) {
        switch item.target {
        case .answer(let id): answers.remove(id)
        case .conversation(let key): hidden.remove(key)
        }
        items.removeAll { $0.id == item.id }
    }
}
