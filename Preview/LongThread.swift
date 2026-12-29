import Foundation

/// The reader stress case is shared by the measurement and the preview, never the developer store.
enum LongThread {
    static var readingSample: [LocalTurn] {
        var result = rows(count: 512)
        let text = (1...120).map { "第 \($0) 段  沿着河岸散步，记录几种天气下的光线。" }.joined(separator: "\n")
        result[1] = result[1].updating(answer: text + "\n旧书店的钥匙在窗台上。", state: "complete")
        return result
    }

    static func rows(count: Int) -> [LocalTurn] {
        let text = String(repeating: "桥下有一家旧书店。沿着河岸散步，记录几种天气下的光线。\n", count: 5)
        return (0..<count).reversed().map { i in
            LocalTurn(id: String(i), site: "Claude", conversation: "long-thread", prompt: "记录第 \(i + 1) 次观察",
                      answer: text + "第 \(i + 1) 次", state: "complete")
        }
    }
}
