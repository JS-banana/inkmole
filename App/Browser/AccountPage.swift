import WebKit

/// An isolated host fixture has one private, nonpersistent web view. It never opens a site.
/// The immutable context can only be renewed by the library for this same view.
struct AccountPage {
    let library: AccountLibrary
    let view: WKWebView
    private let document: DocumentGuard
    private(set) var context: AccountLibrary.PageContext

    init(isolated library: AccountLibrary, profile: AccountProfile, url: URL,
         evidence: AccountPrincipal?) throws {
        self.library = library
        context = try library.attach(profile.key, environment: profile.dataStoreID, at: url, evidence: evidence)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        view = WKWebView(frame: NSRect(x: 0, y: 0, width: 700, height: 450), configuration: configuration)
        document = DocumentGuard(library, context)
        view.navigationDelegate = document
    }

    func authorizing(_ policy: Retention) throws -> AccountPage {
        var next = self
        next.context = try library.authorize(policy, on: context)
        return next
    }

    func afterVisibilityChange() -> AccountPage? {
        guard let updated = library.disabledContext(after: context) else { return nil }
        var next = self
        next.context = updated
        return next
    }

    func allows(_ candidate: WKWebView, fixture: String?) -> Bool {
        candidate === view && !view.isLoading && document.ready && view.url?.absoluteString == "about:blank" &&
        fixture == context.conversation.remote && library.isCurrent(context)
    }
}

/// Replacing a document with the identical about:blank URL must also revoke the old grant.
private final class DocumentGuard: NSObject, WKNavigationDelegate {
    private weak var library: AccountLibrary?
    private let site: Site
    private let viewID: UUID
    private(set) var ready = false

    init(_ library: AccountLibrary, _ page: AccountLibrary.PageContext) {
        self.library = library
        site = page.owner.site
        viewID = page.viewID
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.request.url?.absoluteString == "about:blank" else {
            library?.detach(site, viewID: viewID)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if ready { library?.detach(site, viewID: viewID) }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if ready { library?.detach(site, viewID: viewID) }
        ready = true
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        library?.detach(site, viewID: viewID)
    }
}
