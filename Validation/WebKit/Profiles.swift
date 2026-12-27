import Network
import WebKit

// The runner generates unique identifiers for each run and reuses them across launches.
func profiles(_ phase: String, _ url: URL, _ ids: [UUID]) async throws {
    guard ["seed", "resume", "remove"].contains(phase), ids.count == 2, ids[0] != ids[1] else { throw Failure("Two distinct store IDs required") }
    if phase == "remove" {
        // Initialize WebKit on the main thread before its first async store enumeration.
        _ = WKWebsiteDataStore.nonPersistent()
        for id in ids where await WKWebsiteDataStore.allDataStoreIdentifiers.contains(id) {
            try await WKWebsiteDataStore.remove(forIdentifier: id)
        }
        let remaining = await WKWebsiteDataStore.allDataStoreIdentifiers
        try require(Set(remaining).isDisjoint(with: ids), "Removed both validation profiles")
        return
    }
    var views = [WKWebView]()
    for (i, id) in ids.enumerated() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: id)
        let view = WKWebView(frame: .zero, configuration: configuration)
        views.append(view)
        try await loadPage(view, url: url)
        if phase == "seed" {
            let empty = try await view.evaluateJavaScript("!document.cookie && !localStorage.length")
            try require(empty as? Bool == true, "Clean profile \(i)")
            _ = try await view.callAsyncJavaScript("""
                document.cookie = 'account=' + profile + '; Max-Age=900; Path=/; SameSite=Strict';
                localStorage.setItem('account', profile);
                """, arguments: ["profile": String(i)], in: nil, contentWorld: .page)
        }
    }
    for (i, view) in views.enumerated() {
        let value = try await view.evaluateJavaScript("[document.cookie, localStorage.getItem('account')]")
        try require(value as? [String] == ["account=\(i)", String(i)], "\(phase) profile \(i) cookie + localStorage")
    }
}

func routes(_ ports: [UInt16]) async throws {
    let url = URL(string: "http://amberkeeper.invalid/route")!
    var views = [WKWebView]()
    for port in ports {
        let configuration = WKWebViewConfiguration()
        var proxy = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: .init(rawValue: port)!))
        proxy.allowFailover = false
        let store = WKWebsiteDataStore.nonPersistent()
        store.proxyConfigurations = [proxy]
        configuration.websiteDataStore = store
        let page = WKWebView(frame: .zero, configuration: configuration)
        views.append(page)
        page.load(URLRequest(url: url, timeoutInterval: 5))
    }
    for (i, view) in views.enumerated() {
        try await eventually("profile \(i) proxy navigation") { view.url == url && !view.isLoading }
        let value = try await view.evaluateJavaScript("document.body.textContent.trim()")
        try require(value as? String == String(ports[i]), "Profile \(i) reached its own loopback proxy")
    }
}
