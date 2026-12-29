import Foundation

/// The reader stress case is shared by the measurement and the preview, never the developer store.
enum LongThread {
    static func rows(count: Int) -> [LocalTurn] {
        let text = String(repeating: "桥下有一家旧书店。沿着河岸散步，记录几种天气下的光线。\n", count: 5)
        return (0..<count).reversed().map { i in
            LocalTurn(id: String(i), site: "Claude", conversation: "long-thread", prompt: "记录第 \(i + 1) 次观察",
                      answer: text + "第 \(i + 1) 次", state: "complete")
        }
    }
}
