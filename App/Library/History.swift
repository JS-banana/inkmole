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
    fileprivate let offset: Int
    var turn: LocalTurn { thread.turns[offset] }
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

    func excerpt(displaying title: String) -> String? {
        if term == nil { return scope == .prompt ? nil : answerPreview }
        let result = excerpt
        if let term, scope != .answer, title != turn.title,
           title.range(of: term, options: History.searchOptions) == nil,
           result?.range(of: term, options: History.searchOptions) == nil {
            return excerpt(in: turn.prompt, term: term) ?? result
        }
        return result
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
    private(set) var rows: [LocalTurn]
    private let scope: ReadScope
    private let positions: [ConversationKey: Int]

    // Row offsets refer only to the filtered snapshot. No second copy of searchable text.
    private let threadIndices: [(thread: Int, newestFirst: Int)]
    private let rowOffsets: [[Int]]

    init(_ input: [LocalTurn], scope: ReadScope = .unlinked) {
        self.scope = scope
        if scope == .unlinked && input.allSatisfy({ $0.origin == .unlinked }) {
            rows = input
        } else {
            rows = input.filter { scope.includes($0.key) }
        }
        var positions: [ConversationKey: Int] = [:]
        var indices: [(Int, Int)] = []
        var offsets: [[Int]] = []
        indices.reserveCapacity(rows.count)
        var ordered: [Conversation] = []
        for (offset, row) in rows.enumerated() {
            let key = row.key
            if let index = positions[key] {
                indices.append((index, ordered[index].turns.count))
                ordered[index].turns.append(row)
                offsets[index].append(offset)
            } else {
                positions[key] = ordered.count
                indices.append((ordered.count, 0))
                ordered.append(Conversation(id: key, turns: [row]))
                offsets.append([offset])
            }
        }
        for index in ordered.indices {
            ordered[index].turns.reverse()
            offsets[index].reverse()
        }
        self.positions = positions
        threads = ordered
        threadIndices = indices
        rowOffsets = offsets
    }

    func thread(_ key: ConversationKey) -> Conversation? {
        positions[key].map { threads[$0] }
    }

    func turn(_ reference: TurnReference) -> LocalTurn? {
        thread(reference.conversation)?.turns.first { $0.reference == reference }
    }

    func contains(_ turn: LocalTurn) -> Bool {
        self.turn(turn.reference) == turn
    }

    @concurrent static func project(_ rows: [LocalTurn]) async -> History { History(rows) }

    @concurrent func updating(_ changes: [LocalTurn]) async -> History { applying(changes) }

    /// Only the unlinked SQLite owner supplies these changes. Update an existing reply in
    /// place in its reading order. New submissions lead in the order of first insertion.
    func applying(_ changes: [LocalTurn]) -> History {
        guard scope == .unlinked else { return self }
        var next = self
        var additions: [LocalTurn] = []
        var added: [TurnReference: Int] = [:]
        for change in changes where change.origin == .unlinked {
            if let i = positions[change.key], let j = threads[i].turns.firstIndex(where: { $0.id == change.id }) {
                next.rows[rowOffsets[i][j]] = change
                next.threads[i].turns[j] = change
            } else if let j = added[change.reference] {
                additions[j] = change
            } else {
                added[change.reference] = additions.count
                additions.append(change)
            }
        }
        if additions.isEmpty { return next }
        return History(additions.reversed() + next.rows)
    }

    func position(of turn: LocalTurn) -> Int? {
        guard let thread = thread(turn.key),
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

        func matches(_ text: String, bytes pattern: UnsafePointer<CChar>, count: Int) -> Bool {
            guard !text.isEmpty, count > 0 else { return false }
            let source = literal ? text : text.folding(options: History.searchOptions, locale: nil)
            // UTF-8 substring matching is literal after folding. Both buffers have explicit
            // lengths, so embedded zero bytes are ordinary content, never terminators.
            return source.utf8.withContiguousStorageIfAvailable { bytes in
                guard let base = bytes.baseAddress, bytes.count >= count else { return false }
                return memmem(base, bytes.count, pattern, count) != nil
            } ?? (source.range(of: needle, options: .literal) != nil)
        }
    }

    @concurrent func search(_ query: String, site: Site?, savedOnly: Bool, scope: SearchScope) async -> [HistoryHit] {
        let filter = Filter(query, site: site, savedOnly: savedOnly, scope: scope)
        // Large text searches fan out. An empty query groups the whole snapshot once. Keep partial results private
        // and assemble in original submission order even if a later slice finishes first.
        guard rows.count >= 16_000, !filter.term.isEmpty else { return hits(filter, in: rows.indices) }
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
        if filter.term.isEmpty && !filter.savedOnly && filter.scope == .all {
            return threads.compactMap { thread in
                guard filter.site == nil || filter.site?.rawValue == thread.id.site, !thread.turns.isEmpty else { return nil }
                return HistoryHit(thread: thread, offset: 0, term: nil, scope: filter.scope)
            }
        }
        let count = filter.needle.utf8.count
        let term: String? = filter.term.isEmpty ? nil : filter.term
        let source = filter.site?.rawValue
        // Bind the query buffer once per synchronous slice. A hit borrows a position
        // in its immutable conversation instead of retaining a second copy of the row.
        return filter.needle.withCString { pattern in
            var results: [HistoryHit] = []
            for index in range {
                if Task.isCancelled { return [] }
                let row = rows[index]
                guard source == nil || source == row.site, !filter.savedOnly || row.state == "kept" else { continue }
                let prompt = filter.scope != .answer && (term == nil || filter.matches(row.prompt, bytes: pattern, count: count))
                if !prompt {
                    guard filter.scope != .prompt, let answer = row.answer,
                          term == nil || filter.matches(answer, bytes: pattern, count: count) else { continue }
                }
                let location = threadIndices[index]
                let thread = threads[location.thread]
                results.append(HistoryHit(thread: thread, offset: thread.turns.count - location.newestFirst - 1,
                                          term: term, scope: filter.scope))
            }
            return results
        }
    }
}
