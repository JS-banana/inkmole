import Foundation
import WebKit

struct Sample {
    let prompt: String
    let answer: String

    static let rounds = [
        Sample(prompt: "AK51 校对。请只回复一行，把“清泉”和“苔石”用半角斜杠连接，最后加 615。", answer: "清泉/苔石615"),
        Sample(prompt: """
            AK52 请把下面两行按相反顺序输出，只输出两行原文，不加解释。
            清晨 · 甲，17
            傍晚 · 乙，29
            """, answer: "傍晚 · 乙，29\n清晨 · 甲，17"),
        Sample(prompt: """
            AK53 请只输出下方 Python 代码块，把 704 改为 805，保留空行及四格缩进。

            def amber():
                name = "云雀"

                return name + "704"
            """, answer: "def amber():\n    name = \"云雀\"\n\n    return name + \"805\"")
    ]
}

struct Reading: Decodable, Equatable {
    struct Row: Decodable, Equatable {
        let index, qBytes, aBytes, rawBytes: Int
        let qOK, aOK, ended, ambiguous: Bool
    }

    let pending: Bool
    let items, users, markers: Int
    let strategy: String
    let rows: [Row]

    private static let script = Result { try pageScript("Check") }

    static func check(_ view: WKWebView, site: Site, rules: SiteRules, fixture: Bool = false) async throws -> Reading? {
        guard let url = view.url, fixture || site.permits(url) else { return nil }
        let arguments: [String: Any] = [
            "origin": "https://\(site.url.host!)", "path": url.path, "fixture": fixture,
            "rules": rules.fields, "site": site.rawValue, "examples": Sample.rounds.map { ["prompt": $0.prompt, "answer": $0.answer] }
        ]
        let value = try await view.callAsyncJavaScript(script.get(), arguments: arguments, in: nil,
                                                       contentWorld: .defaultClient)
        guard view.url == url, let data = value as? [String: Any] else { return nil }
        return try JSONDecoder().decode(Reading.self, from: JSONSerialization.data(withJSONObject: data))
    }
}

struct SampleObservation {
    private var document: URL?
    private var last: [Int: (row: Reading.Row, since: ContinuousClock.Instant)] = [:]

    mutating func status(_ reading: Reading?, url: URL?, now: ContinuousClock.Instant = .now) -> String {
        if document != url || reading == nil {
            last.removeAll()
            document = url
        }
        guard let reading else { return "等待官网会话" }
        let ids = Set(reading.rows.map(\.index))
        last = last.filter { ids.contains($0.key) }
        guard !ids.isEmpty else { return "等待样本 · \(reading.items) 个消息节点 · 提问 \(reading.users) · 标记 \(reading.markers) · \(reading.strategy)" }
        guard ids.count == reading.rows.count else {
            last.removeAll()
            return "有重复样本，无法判定"
        }
        return reading.rows.map { row in
            if last[row.index]?.row != row { last[row.index] = (row, now) }
            let stable = last[row.index]!.since.duration(to: now) >= .milliseconds(900)
            let input = row.qOK ? "提问✓" : "提问≠"
            let reply = row.aBytes == 0 ? "等回答" : row.aOK ? "回答✓" : "回答≠"
            let raw = row.rawBytes != row.aBytes ? "(原\(row.rawBytes))" : ""
            let status = row.ambiguous ? "结构不明" :
                !row.ended ? (reading.pending ? "生成中" : "未确认结束") :
                !stable ? "复核中" : row.aOK && row.qOK ? "通过" : "有差异"
            return "\(row.index + 1) · \(input)\(row.qBytes) \(reply)\(row.aBytes)\(raw) · \(status)"
        }.joined(separator: "     ")
    }
}
