import WebKit

// Same readiness check as the optional Electron comparison. No extension or proxy.
func compare(port: UInt16, count: Int) async throws {
    let url = URL(string: "http://127.0.0.1:\(port)/")!
    let pages = (0..<count).map { _ in
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 450, height: 420), configuration: configuration)
        page.load(URLRequest(url: url))
        return page
    }
    for page in pages {
        try await eventually("comparison page") { page.url == url && !page.isLoading }
        let loaded = try await page.evaluateJavaScript("typeof ask === 'function'")
        guard loaded as? Bool == true else { throw Failure("Missing local page") }
    }
    FileHandle.standardOutput.write(Data("READY\n".utf8))
    try await Task.sleep(for: .seconds(5))
    withExtendedLifetime(pages) {}
}
