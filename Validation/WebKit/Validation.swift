import AppKit
import WebKit

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

func require(_ ok: Bool, _ name: String) throws {
    guard ok else { throw Failure(name) }
    print("PASS", name)
}

func eventually(_ name: String, _ condition: () async throws -> Bool) async throws {
    let end = ContinuousClock.now + .seconds(6)
    while ContinuousClock.now < end {
        if try await condition() { return }
        try await Task.sleep(for: .milliseconds(35))
    }
    throw Failure("Timed out: \(name)")
}

func loadPage(_ page: WKWebView, url: URL) async throws {
    page.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5))
    try await eventually("page load \(url.host() ?? "")") {
        page.url == url && !page.isLoading
    }
}

@main
struct Validation {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(40))
            print("FAIL validation exceeded 40 seconds")
            exit(1)
        }
        Task { @MainActor in
            do {
                try await run()
                exit(0)
            } catch {
                let failure = error as? Failure
                print("FAIL", failure?.description ?? String(describing: type(of: error)))
                exit(1)
            }
        }
        app.run()
    }

    static func run() async throws {
        let arguments = CommandLine.arguments
        if arguments.count == 4, arguments[1] == "compare",
           let port = UInt16(arguments[2]), let count = Int(arguments[3]), [0, 1, 3, 5].contains(count) {
            try await compare(port: port, count: count)
            return
        }
        guard arguments.count >= 4, let a = UInt16(arguments[2]), let b = UInt16(arguments[3]),
              a != b, a > 0, b > 0 else { throw Failure("Use make verify") }
        let url = URL(string: "http://127.0.0.1:\(a)/")!
        if arguments[1] == "profiles", arguments.count == 7 {
            return try await profiles(arguments[4], url, arguments.dropFirst(5).compactMap(UUID.init(uuidString:)))
        }
        guard arguments[1] == "web", arguments.count == 6, let port = UInt16(arguments[4]) else {
            throw Failure("Use make verify")
        }
        try await routes([a, b])
        let secure = URL(string: "https://127.0.0.1:\(port)/")!
        let http = Browser()
        let certificate = try Data(contentsOf: URL(filePath: arguments[5]))
        let https = Browser(certificate: certificate)
        let other = Browser(certificate: certificate)
        try await other.start(url: secure)
        try await loadPage(other.page, url: secure)
        try await http.start(url: url)
        try await https.start(url: secure)
        try await loadPage(http.page, url: url)
        try await loadPage(https.page, url: secure)

        async let first: String = ask(http, id: "a", prompt: "周末安排\n    徒步 ⛰️")
        async let second: String = ask(https, id: "b", prompt: "保留缩进\n    print(\"琥珀\")\n")
        async let third: String = ask(other, id: "c", prompt: "同一站点 · 独立会话")
        _ = try await (first, second, third)
        try require([http, https, other].allSatisfy { $0.requests.count == 1 && $0.responses.count == 1 },
                    "Parallel requests stayed in their own views")
        try await snapshot(https.page)
        try await ask(https, id: "cancel", prompt: "继续", stop: true)
        try await ask(https, id: "retry", prompt: "继续")
        try require(https.requests.count == 3, "Identical prompts kept distinct attempts")
        let prior = try await https.page.evaluateJavaScript("Array.from(document.querySelectorAll('article'), a => a.dataset.state)")
        try require(prior as? [String] == ["complete", "stopped", "complete"], "Stopped turn stayed incomplete")
        // Navigate after the request arrived, before the server emits its terminal event.
        let outgoing = #"{"id":"leaving","prompt":"离开前已提交"}"#
        _ = try await https.page.callAsyncJavaScript("void ask(payload); return true",
            arguments: ["payload": outgoing], in: nil, contentWorld: .page)
        try await eventually("outgoing request before navigation") { https.requests.values.contains(outgoing) }
        let inFlight = try await https.page.evaluateJavaScript("document.getElementById('leaving').dataset.state")
        try require(inFlight as? String == "pending", "Observed input while the page was still waiting")
        try await loadPage(https.page, url: secure.appending(queryItems: [.init(name: "new", value: "1")]))
        try await ask(https, id: "next", prompt: "新的会话")
        let ids = try await https.page.evaluateJavaScript("Array.from(document.querySelectorAll('article'), a => a.id)")
        try require(ids as? [String] == ["next"] && https.requests.values.contains(outgoing), "New document did not render the old turn")
        print("Observed onResponseStarted fields:", https.starts.values.first ?? [])
        print("Observed onCompleted fields:", https.responses.values.first ?? [])
        try https.setHostAccess(false)
        let requests = Set(https.requests.keys)
        let starts = Set(https.starts.keys)
        let responses = Set(https.responses.keys)
        try await ask(https, id: "private", prompt: "不应采集", observe: false)
        try https.setHostAccess(true)
        try await ask(https, id: "control", prompt: "恢复权限")
        let added = Set(https.requests.keys).subtracting(requests)
        try require(added.count == 1 && added == Set(https.responses.keys).subtracting(responses)
                    && added == Set(https.starts.keys).subtracting(starts),
                    "Only the positive control was observed after permission changes")
        try await compareOneQuestion(http: http, https: https, other: other)
    }

    @discardableResult
    static func ask(_ browser: Browser, id: String, prompt: String, stop: Bool = false,
                    observe: Bool = true) async throws -> String {
        let view = browser.page
        let bytes = try JSONEncoder().encode(["id": id, "prompt": prompt])
        let payload = String(decoding: bytes, as: UTF8.self)
        let label = "\(view.url!.scheme!) \(id)"
        let reads = try await view.callAsyncJavaScript("return await ask(payload, stop)",
            arguments: ["payload": payload, "stop": stop], in: nil, contentWorld: .page)
        if !stop {
            try require((reads as? Int ?? 0) >= 2, "\(label) separate SSE reads and exact server echo")
        }

        // Read the rendered nodes from an isolated world, independent of the network events.
        let result = try await view.callAsyncJavaScript("""
            const item = document.getElementById(id);
            return [item.dataset.state, ...Array.from(item.querySelectorAll('pre'), p => p.textContent)];
            """, arguments: ["id": id], in: nil, contentWorld: .defaultClient)
        let source = view.url?.scheme == "https" ? "HTTPS" : "Rust"
        let expected = [stop ? "stopped" : "complete", prompt, stop ? "" : "这是来自 \(source) 的独立回复。"]
        guard let output = result as? [String], output.count == 3 else { throw Failure("Invalid transcript") }
        try require(output == expected && output[1].utf8.elementsEqual(prompt.utf8), "\(label) rendered text and terminal state")
        guard observe else { return output[2] }
        try await eventually("\(label) exact extension bytes and request ID") {
            guard let match = browser.requests.first(where: { Data($0.value.utf8) == bytes }) else { return false }
            return stop || (browser.starts[match.key] != nil && browser.responses[match.key] != nil)
        }
        print("PASS", label, "extension POST body matches all", bytes.count, "bytes")
        return output[2]
    }

    static func snapshot(_ page: WKWebView) async throws {
        let image = try await page.takeSnapshot(configuration: nil)
        guard let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            throw Failure("WebKit did not return a snapshot")
        }
        try png.write(to: URL(filePath: ".build/visible-answer.png"), options: .atomic)
    }
}
