import Foundation

nonisolated struct ConversationKey: Hashable, Sendable {
    let site: String
    let remote: String
    let origin: RecordOrigin

    init(site: String, remote: String, origin: RecordOrigin = .unlinked) {
        self.site = site
        self.remote = remote
        self.origin = origin
    }
}

nonisolated extension LocalTurn {
    var key: ConversationKey { .init(site: site, remote: conversation, origin: origin) }
    var reference: TurnReference { .init(conversation: key, localID: id) }
    var title: String {
        prompt.split(maxSplits: 1, whereSeparator: \.isNewline).first.map(String.init) ?? prompt
    }
}

nonisolated struct Conversation: Identifiable, Sendable {
    let id: ConversationKey
    fileprivate(set) var turns: [LocalTurn] // in reading order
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
    let scope: SearchScope
    var id: TurnReference { turn.reference }

    // Derive the preview only for rendered rows. A full library of hit snippets
    // need not exist on every keystroke.
    var excerpt: String? {
        guard let term else { return nil }
        // A repeated prompt alone cannot distinguish different replies. Prefer a matching
        // passage of a retained answer unless the user is searching questions only.
        if scope != .prompt, let answer = turn.answer {
            if let excerpt = excerpt(in: answer, term: term) { return excerpt }
            if scope == .all, turn.title.prefix(26).range(of: term, options: History.searchOptions) != nil {
                return answerPreview
            }
        }
        return scope == .answer ? nil : excerpt(in: turn.prompt, term: term)
    }

    var answerPreview: String? {
        guard let answer = turn.answer else { return turn.savedLabel }
        return answer.prefix(76).split(whereSeparator: \.isNewline).first.map(String.init)
    }

    private func excerpt(in text: String, term: String) -> String? {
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

    // Row offsets refer only to the filtered snapshot. No second copy of searchable text.
    private let threadIndices: [Int]

    init(_ input: [LocalTurn], scope: ReadScope = .unlinked) {
        if scope == .unlinked && input.allSatisfy({ $0.origin == .unlinked }) {
            rows = input
        } else {
            rows = input.filter { scope.includes($0.key) }
        }
        var positions: [ConversationKey: Int] = [:]
        var indices: [Int] = []
        indices.reserveCapacity(rows.count)
        var ordered: [Conversation] = []
        for row in rows {
            let key = row.key
            if let index = positions[key] {
                ordered[index].turns.append(row)
                indices.append(index)
            } else {
                positions[key] = ordered.count
                indices.append(ordered.count)
                ordered.append(Conversation(id: key, turns: [row]))
            }
        }
        for index in ordered.indices { ordered[index].turns.reverse() }
        threads = ordered
        threadIndices = indices
    }

    func contains(_ turn: LocalTurn) -> Bool {
        rows.first(where: { $0.reference == turn.reference }) == turn
    }

    func position(of turn: LocalTurn) -> Int? {
        guard let thread = threads.first(where: { $0.id == turn.key }),
              let index = thread.turns.firstIndex(where: { $0.id == turn.id }) else { return nil }
        return index + 1
    }

    static let searchOptions: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

    private struct Filter: Sendable {
        let term: String
        let site: Site?
        let savedOnly: Bool
        let scope: SearchScope
        let literal: Bool
        let needle: String

        init(_ query: String, site: Site?, savedOnly: Bool, scope: SearchScope) {
            term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            self.site = site
            self.savedOnly = savedOnly
            self.scope = scope
            literal = term.unicodeScalars.allSatisfy { (0x4E00...0x9FFF).contains($0.value) }
            needle = literal ? term : term.folding(options: History.searchOptions, locale: nil)
        }

        func matches(_ text: String) -> Bool {
            guard !text.isEmpty, !needle.isEmpty else { return false }
            let source = literal ? text : text.folding(options: History.searchOptions, locale: nil)
            // UTF-8 substring matching is literal after folding. Both buffers have explicit
            // lengths, so embedded zero bytes are ordinary content, never terminators.
            return source.utf8.withContiguousStorageIfAvailable { bytes in
                guard let base = bytes.baseAddress, bytes.count >= needle.utf8.count else { return false }
                return needle.withCString { memmem(base, bytes.count, $0, needle.utf8.count) != nil }
            } ?? (source.range(of: needle, options: .literal) != nil)
        }
    }

    @concurrent func search(_ query: String, site: Site?, savedOnly: Bool, scope: SearchScope) async -> [HistoryHit] {
        let filter = Filter(query, site: site, savedOnly: savedOnly, scope: scope)
        // Only the expensive mixed-language scan fans out. Keep partial results private
        // and assemble in original submission order even if a later slice finishes first.
        guard rows.count >= 16_000, !filter.literal else { return hits(filter, in: rows.indices) }
        return await withTaskGroup(of: (Int, [HistoryHit]).self) { group in
            let count = 4
            for part in 0..<count {
                let range = (part * rows.count / count)..<((part + 1) * rows.count / count)
                group.addTask { (part, hits(filter, in: range)) }
            }
            var chunks = Array(repeating: [HistoryHit](), count: count)
            for await (part, results) in group { chunks[part] = results }
            return Task.isCancelled ? [] : chunks.flatMap { $0 }
        }
    }

    func hits(_ query: String, site: Site?, savedOnly: Bool, scope: SearchScope) -> [HistoryHit] {
        hits(Filter(query, site: site, savedOnly: savedOnly, scope: scope), in: rows.indices)
    }

    private func hits(_ filter: Filter, in range: Range<Int>) -> [HistoryHit] {
        if filter.term.isEmpty && !filter.savedOnly {
            return threads.compactMap { thread in
                guard filter.site == nil || filter.site?.rawValue == thread.id.site, let first = thread.turns.first else { return nil }
                return HistoryHit(thread: thread, turn: first, term: nil, scope: filter.scope)
            }
        }
        var results: [HistoryHit] = []
        for index in range {
            if Task.isCancelled { return [] }
            let row = rows[index]
            guard filter.site == nil || filter.site?.rawValue == row.site, !filter.savedOnly || row.state == "kept" else { continue }
            let prompt = filter.term.isEmpty || (filter.scope != .answer && filter.matches(row.prompt))
            guard prompt || (filter.scope != .prompt && row.answer.map(filter.matches) == true) else { continue }
            results.append(HistoryHit(thread: threads[threadIndices[index]], turn: row,
                                      term: filter.term.isEmpty ? nil : filter.term, scope: filter.scope))
        }
        return results
    }
}
