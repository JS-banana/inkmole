import Foundation

struct ConversationKey: Hashable {
    let site: String
    let remote: String
}

extension LocalTurn {
    var key: ConversationKey { .init(site: site, remote: conversation) }
    var title: String {
        prompt.split(whereSeparator: \.isNewline).first.map(String.init) ?? prompt
    }
}

struct Conversation: Identifiable {
    let id: ConversationKey
    let turns: [LocalTurn] // in reading order
    var title: String { turns.first?.title ?? "未命名对话" }
}

enum SearchScope: String, CaseIterable {
    case all = "全部文字"
    case prompt = "只搜提问"
    case answer = "只搜回答"
}

struct HistoryHit: Identifiable {
    let thread: Conversation
    let turn: LocalTurn
    let excerpt: String?
    var id: String { turn.id }
}

// The store returns newest submissions first. Group by identity, never by title or question.
struct History {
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

    func hits(_ query: String, site: Site?, savedOnly: Bool, scope: SearchScope) -> [HistoryHit] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        func snippet(_ value: String) -> String? {
            guard let match = value.range(of: term, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) else {
                return nil
            }
            let start = value.index(match.lowerBound, offsetBy: -14, limitedBy: value.startIndex) ?? value.startIndex
            let content = value[start...].prefix(90).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return (start == value.startIndex ? "" : "…") + content
        }
        if term.isEmpty && !savedOnly {
            return threads.compactMap { thread in
                guard site == nil || site?.rawValue == thread.id.site, let first = thread.turns.first else { return nil }
                return HistoryHit(thread: thread, turn: first, excerpt: nil)
            }
        }
        let byID = Dictionary(uniqueKeysWithValues: threads.map { ($0.id, $0) })
        return rows.compactMap { row in
            guard site == nil || site?.rawValue == row.site, !savedOnly || row.state == "kept",
                  let thread = byID[row.key] else { return nil }
            if term.isEmpty { return HistoryHit(thread: thread, turn: row, excerpt: nil) }
            let question = scope == .answer ? nil : snippet(row.prompt)
            let answer = scope == .prompt ? nil : row.answer.flatMap(snippet)
            guard let excerpt = question ?? answer else { return nil }
            return HistoryHit(thread: thread, turn: row, excerpt: excerpt)
        }
    }
}
