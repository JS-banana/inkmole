import Security
import WebKit

// A single logical tab in an ephemeral browser. WebKit routes webRequest through the tab.
@MainActor
final class Browser: NSObject, WKNavigationDelegate, WKWebExtensionControllerDelegate, WKWebExtensionWindow, WKWebExtensionTab {
    private let controller: WKWebExtensionController
    let page: WKWebView
    private(set) var ready = false
    private(set) var requests = [String: String]()
    private(set) var starts = [String: [String]]()
    private(set) var responses = [String: [String]]()

    private let certificate: Data?
    private var server: URL?
    private var context: WKWebExtensionContext?

    init(certificate: Data? = nil) {
        self.certificate = certificate
        let settings = WKWebExtensionController.Configuration.nonPersistent()
        settings.defaultWebsiteDataStore = .nonPersistent()
        controller = WKWebExtensionController(configuration: settings)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.webExtensionController = controller
        page = WKWebView(frame: CGRect(x: 0, y: 0, width: 450, height: 420), configuration: configuration)
        super.init()
        controller.delegate = self
        page.navigationDelegate = self
    }

    func start(url: URL) async throws {
        server = url
        let folder = Bundle.main.resourceURL!.appending(path: "Extension", directoryHint: .isDirectory).absoluteURL
        let ext = try await WKWebExtension(resourceBaseURL: folder)
        let context = WKWebExtensionContext(for: ext)
        self.context = context
        context.hasAccessToPrivateData = true
        context.setPermissionStatus(.grantedExplicitly, for: .webRequest)
        context.setPermissionStatus(.grantedExplicitly, for: .nativeMessaging)
        let pattern = try WKWebExtension.MatchPattern(string: "\(url.scheme!)://127.0.0.1/*")
        context.setPermissionStatus(.grantedExplicitly, for: pattern)
        try controller.load(context)
        try await context.loadBackgroundContent()
        try require(context.openTabs.count == 1 && context.hasPermission(.webRequest, in: self)
            && context.hasAccess(to: url, in: self), "Web Extension tab and origin permission")
        try await eventually("extension background ready") { self.ready }
    }

    func setHostAccess(_ allow: Bool) throws {
        guard let context, let server else { throw Failure("Missing context") }
        context.grantedPermissionMatchPatterns = [:]
        let pattern = try WKWebExtension.MatchPattern(string: "\(server.scheme!)://127.0.0.1/*")
        context.setPermissionStatus(allow ? .grantedExplicitly : .deniedExplicitly, for: pattern)
        try require(context.hasAccess(to: server.appending(path: "chat"), in: self) == allow,
                    allow ? "Restored host access" : "Revoked host access")
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let server, let url = action.request.url, action.targetFrame?.isMainFrame == true,
              url.scheme == server.scheme, url.host == "127.0.0.1", url.port == server.port,
              url.path == "/" else { return .cancel }
        return .allow
    }

    // Trust only the exact one-run, self-signed loopback leaf. No keychain changes.
    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              space.host == "127.0.0.1", space.port == server?.port,
              let trust = space.serverTrust, let certificate,
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first, SecCertificateCopyData(leaf) as Data == certificate,
              SecTrustSetAnchorCertificates(trust, [leaf] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil) else {
            return (.cancelAuthenticationChallenge, nil)
        }
        return (.useCredential, URLCredential(trust: trust))
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                openWindowsFor context: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        [self]
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                focusedWindowFor context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        self
    }

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { [self] }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { self }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { true }
    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { self }
    func webView(for context: WKWebExtensionContext) -> WKWebView? { page }

    func webExtensionController(_ controller: WKWebExtensionController, sendMessage message: Any,
                                toApplicationWithIdentifier applicationIdentifier: String?,
                                for context: WKWebExtensionContext) async throws -> Any? {
        guard applicationIdentifier == "com.amberkeeper.validation",
              let event = message as? [String: Any] else { return nil }
        if event["phase"] as? String == "ready" { ready = true }
        if let id = event["id"] as? String {
            if let text = event["text"] as? String { requests[id] = text }
            if event["phase"] as? String == "started" { starts[id] = event["fields"] as? [String] }
            if event["status"] as? Int == 200 { responses[id] = event["fields"] as? [String] }
        }
        return true
    }
}
