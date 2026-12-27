import Foundation

// Do not benchmark a real library. Measure the same grouping and search operations
// as the product, excluding fixture generation, SQLite I/O and view layout.
func measureHistory() throws {
    let sites = Site.allCases
    let body = String(repeating: "桥下有一家书店。雨过天晴，我们沿着河岸散步。A quiet afternoon on the canal.\n", count: 5)
    func elapsed(_ start: ContinuousClock.Instant) -> Double {
        let delta = start.duration(to: .now).components
        return Double(delta.seconds) * 1000 + Double(delta.attoseconds) / 1e15
    }
    for size in [1_000, 10_000, 100_000] {
        let rows: [LocalTurn] = (0..<size).reversed().map { n in
            let topic = n / 8
            let target = n % 100 == 0 ? "木棉" : "沿河"
            return LocalTurn(id: String(n), site: sites[topic % 3].rawValue, conversation: String(topic),
                             prompt: "\(target)的照片第 \(n) 张", answer: body + "\(n)", state: "complete")
        }
        let start = ContinuousClock.now
        let history = History(rows)
        let group = elapsed(start)
        let queries = ["木棉", "unavailable", "书店", "木棉", "unavailable", "书店"]
        var stats: [Double] = []
        for query in queries {
            let begin = ContinuousClock.now
            let hits = history.hits(query, site: nil, savedOnly: false, scope: .all)
            stats.append(elapsed(begin))
            let expected = query == "木棉" ? size / 100 : query == "书店" ? size : 0
            guard hits.count == expected else { throw NSError(domain: "Incorrect benchmark result", code: 1) }
        }
        print("MEASURE", size, "rows", history.threads.count, "threads. Grouping ms", Int(group.rounded()),
              "search ms (1%, 0%, 100% twice)", stats.map { Int($0.rounded()) })
    }
}
