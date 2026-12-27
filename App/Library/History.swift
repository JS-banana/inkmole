import Foundation

nonisolated struct ConversationKey: Hashable, Sendable {
    let site: String
    let remote: String
}

nonisolated extension LocalTurn {
    var key: ConversationKey { .init(site: site, remote: conversation) }
    var title: String {
        prompt.split(whereSeparator: \.isNewline).first.map(String.init) ?? prompt
    }
}

nonisolated struct Conversation: Identifiable, Sendable {
    let id: ConversationKey
    let turns: [LocalTurn] // in reading order
    var title: String { turns.first?.title ?? "未命名对话" }
}

nonisolated enum SearchScope: String, CaseIterable, Sendable {
    case all = "全部文字"
    case prompt = "只搜提问"
    case answer = "只搜回答"
}

nonisolated struct HistoryHit: Identifiable, Sendable {
    let thread: Conversation
    let turn: LocalTurn
    let term: String?
    let answerHit: Bool
    var id: String { turn.id }

    // Derive the preview only for rendered rows. A full library of hit snippets
    // need not exist on every keystroke.
    var excerpt: String? {
        guard let term else { return nil }
        let text = answerHit ? (turn.answer ?? "") : turn.prompt
        guard let match = text.range(of: term, options: History.searchOptions) else { return nil }
        let start = text.index(match.lowerBound, offsetBy: -14, limitedBy: text.startIndex) ?? text.startIndex
        let content = text[start...].prefix(90).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return (start == text.startIndex ? "" : "…") + content
    }
}

// The store returns newest submissions first. Group by identity, never by title or question.
nonisolated struct History: Sendable {
    private(set) var threads: [Conversation] = []
    let rows: [LocalTurn]

    init(_ rows: [LocalTurn]) {
        self.rows = rows
        let groups = Dictionary(grouping: rows, by: \.key)
        var seen = Set<ConversationKey>()
        for row in rows where seen.insert(row.key).inserted {
            guard let members = groups[row.key] else { continue }
            threads.append(Conversation(id: row.key, turns: members.reversed()))
        }
    }

    func position(of turn: LocalTurn) -> Int? {
        guard let thread = threads.first(where: { $0.id == turn.key }),
              let index = thread.turns.firstIndex(where: { $0.id == turn.id }) else { return nil }
        return index + 1
    }

    static let searchOptions: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

    @concurrent func search(_ query: String, site: Site?, savedOnly: Bool, scope: SearchScope) async -> [HistoryHit] {
        hits(query, site: site, savedOnly: savedOnly, scope: scope)
    }

    func hits(_ query: String, site: Site?, savedOnly: Bool, scope: SearchScope) -> [HistoryHit] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if term.isEmpty && !savedOnly {
            return threads.compactMap { thread in
                guard site == nil || site?.rawValue == thread.id.site, let first = thread.turns.first else { return nil }
                return HistoryHit(thread: thread, turn: first, term: nil, answerHit: false)
            }
        }
        let han = term.unicodeScalars.allSatisfy { (0x4E00...0x9FFF).contains($0.value) }
        let needle = han ? term : term.folding(options: Self.searchOptions, locale: nil)
        func matches(_ text: String) -> Bool {
            let source = han ? text : text.folding(options: Self.searchOptions, locale: nil)
            return source.range(of: needle, options: .literal) != nil
        }
        let byID = Dictionary(uniqueKeysWithValues: threads.map { ($0.id, $0) })
        var results: [HistoryHit] = []
        for row in rows {
            if Task.isCancelled { return [] }
            guard site == nil || site?.rawValue == row.site, !savedOnly || row.state == "kept" else { continue }
            let prompt = term.isEmpty || (scope != .answer && matches(row.prompt))
            guard prompt || (scope != .prompt && row.answer.map(matches) == true),
                  let thread = byID[row.key] else { continue }
            results.append(HistoryHit(thread: thread, turn: row, term: term.isEmpty ? nil : term, answerHit: !prompt))
        }
        return results
    }
}
