import AppKit
import WebKit

nonisolated enum ConversationRoute: Hashable, Sendable {
    case standard, chatGPTUC
}

enum Site: String, CaseIterable, Sendable {
    case chatGPT = "ChatGPT"
    case claude = "Claude"
    case deepSeek = "DeepSeek"

    var url: URL {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/")!
        case .claude: URL(string: "https://claude.ai/new")!
        case .deepSeek: URL(string: "https://chat.deepseek.com/")!
        }
    }

    // These WebKit profile identifiers must survive rebuilds and changes in tab order.
    var profileID: UUID {
        switch self {
        case .chatGPT: UUID(uuidString: "96F6B454-D38F-4360-B2F9-34001D27FF24")!
        case .claude: UUID(uuidString: "341DD31E-937D-415E-A0C4-80BE5ADC6E9F")!
        case .deepSeek: UUID(uuidString: "FF94453B-4C99-4E0C-B5E1-3C988D48FCA8")!
        }
    }

    func permits(_ current: URL) -> Bool {
        guard current.scheme == "https", current.host == url.host, current.port == nil,
              current.user == nil, current.password == nil else { return false }
        let prefix: String
        switch self {
        case .chatGPT: prefix = current.path.hasPrefix("/uc/") ? "/uc/" : "/c/"
        case .claude: prefix = "/chat/"
        case .deepSeek: prefix = "/a/chat/s/"
        }
        guard current.path.hasPrefix(prefix) else { return false }
        let id = current.path.dropFirst(prefix.count)
        return id.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil
    }

    func conversationURL(_ id: String, route: ConversationRoute = .standard) -> URL? {
        guard route == .standard || self == .chatGPT,
              id.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil else { return nil }
        let base = switch self {
        case .chatGPT: route == .chatGPTUC ? "https://chatgpt.com/uc/" : "https://chatgpt.com/c/"
        case .claude: "https://claude.ai/chat/"
        case .deepSeek: "https://chat.deepseek.com/a/chat/s/"
        }
        guard let destination = URL(string: base + id), permits(destination) else { return nil }
        return destination
    }

    func open(at destination: URL? = nil) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: profileID)
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1100, height: 740), configuration: config)
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: destination.flatMap { permits($0) ? $0 : nil } ?? url))
        return view
    }
}
