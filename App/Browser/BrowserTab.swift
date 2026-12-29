import Observation
import WebKit

@MainActor @Observable
final class BrowserTab: NSObject, WKUIDelegate, WKNavigationDelegate, NSWindowDelegate {
    let site: Site
    let view: WKWebView
    private(set) var host: String
    private(set) var navigating = false
    private(set) var sample: AccountPage?
    let profileName: String
    var isAvailable: Bool {
        guard !closed else { return false }
        if let sample { return sample.library.isCurrent(sample.context) }
        return true
    }
    var isSample: Bool { sample != nil }
    weak var rule: RecordingRule?
    private(set) var result: LiveRecorder.Receipt?
    private(set) var generating = false
    private(set) var needsAttention = false
    @ObservationIgnored private(set) var changingPolicy = false
    var canObserve: Bool {
        guard isAvailable else { return false }
        if let sample { return !sample.library.inTrash(sample.context.conversation) }
        guard !navigating, !view.isLoading, let url = view.url, url.scheme == "https",
              url.host == site.url.host, url.port == nil, url.user == nil, url.password == nil else { return false }
        return url.path == site.url.path || site.permits(url)
    }
    private(set) var scope: Retention = .off
    private(set) var status = "未开启本地保存"
    private(set) var selection: LocalTurn?
    var issue: String?

    #if PREVIEW
    @ObservationIgnored private(set) var samplePollCount = 0
    #endif
    @ObservationIgnored weak var lastResponder: NSView?
    @ObservationIgnored private var revision = UUID()
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var recorder: LiveRecorder?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var popups: [NSWindow] = []
    var popupViews: [WKWebView] { popups.compactMap { $0.contentView as? WKWebView } }
    @ObservationIgnored private let openStore: () throws -> RecordStore

    init(site: Site, destination: URL?, openStore: @escaping () throws -> RecordStore) {
        self.site = site
        self.view = site.open(at: destination)
        self.host = "正在载入"
        self.profileName = "未关联账号"
        self.openStore = openStore
        super.init()
        view.navigationDelegate = self
        view.uiDelegate = self
    }

    init(sample: AccountPage, profileName: String) {
        self.sample = sample
        self.site = sample.context.owner.site
        self.profileName = profileName
        self.view = sample.view
        self.host = site.url.host ?? site.rawValue
        self.openStore = { throw AccountLibrary.Failure.denied }
        super.init()
        // AccountPage keeps its navigation guard. Sample pages cannot create windows or leave about:blank.
    }

    private var rules: SiteRules {
        get throws {
            guard let url = Bundle.main.url(forResource: "Rules", withExtension: "json") else {
                throw NSError(domain: "Missing rules", code: 1)
            }
            return try SiteRules.load(url)
        }
    }

    func visibilityChanged(_ key: ConversationKey) {
        guard let page = sample, page.context.conversation == key else { return }
        result = nil
        issue = nil
        guard let refreshed = page.afterVisibilityChange() else {
            rule?.interrupt(.identity)
            return
        }
        sample = refreshed
        rule?.interrupt(page.library.inTrash(key) ? .trash : .document)
    }

    func rememberResponder() {
        guard let responder = view.window?.firstResponder as? NSView,
              responder === view || responder.isDescendant(of: view) else { return }
        lastResponder = responder
    }

    func startObserving(_ value: Retention) {
        guard let rule, rule.authorized, !rule.globalPause, rule.choice == value, value != .off,
              scope == .off, canObserve else { return }
        changingPolicy = true
        defer { changingPolicy = false }
        do {
            let observer: LiveRecorder
            let fixture = sample?.context.conversation.remote
            let address = fixture.flatMap { site.conversationURL($0) }
            if let sample {
                let authorized = try sample.authorizing(value)
                self.sample = authorized
                observer = try LiveRecorder(page: authorized, rules: rules)
            } else {
                let store = try openStore()
                try store.checkAccess()
                observer = try LiveRecorder(site: site, rules: rules, store: store, retention: value)
            }
            issue = nil
            recorder = observer
            scope = value
            status = "正在准备保存…"
            task = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    do {
                        if let sample = self.sample, !sample.allows(self.view, fixture: fixture),
                           sample.library.isCurrent(sample.context), self.view.isLoading || self.view.url == nil {
                            try await Task.sleep(for: .milliseconds(30))
                            continue
                        }
                        let message = try await observer.poll(self.view, fixture: fixture, waitWhenIdle: true)
                        guard !Task.isCancelled, self.recorder === observer else { return }
                        #if PREVIEW
                        if self.isSample { self.samplePollCount += 1 }
                        #endif
                        if let receipt = observer.receipt, self.result != receipt { self.result = receipt }
                        if self.generating != observer.generating { self.generating = observer.generating }
                        if self.needsAttention != observer.needsAttention { self.needsAttention = observer.needsAttention }
                        if self.status != message { self.status = message }
                        self.selection = observer.selectable(at: address ?? self.view.url)
                    } catch let error as NSError where error.domain == WKError.errorDomain {
                        guard !Task.isCancelled else { return }
                        self.status = "网页切换中，正在重新确认"
                        self.selection = nil
                    } catch {
                        guard !Task.isCancelled else { return }
                        self.rule?.interrupt(self.isAvailable ? .write : .identity)
                        return
                    }
                    let delay = observer.awakened ? 40 : 350
                    do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                }
            }
        } catch {
            rule.interrupt(isAvailable ? .write : .identity)
        }
    }

    func stopObserving() {
        changingPolicy = true
        defer { changingPolicy = false }
        generating = false
        needsAttention = false
        revision = UUID()
        task?.cancel()
        task = nil
        if let sample, sample.library.isCurrent(sample.context) {
            // Retain the renewed off-context. Revoking it synchronously stops its observer.
            self.sample = (try? sample.authorizing(.off)) ?? sample
        }
        recorder?.stop()
        recorder = nil
        selection = nil
        scope = .off
        status = "未开启本地保存"
    }

    func keep(_ id: String) async {
        guard let recorder else { return }
        do {
            try await recorder.keep(id: id, in: view, fixture: sample?.context.conversation.remote)
            guard self.recorder === recorder else { return }
            selection = nil
            result = .kept
            status = "已保留为精选回答"
        } catch {
            guard self.recorder === recorder else { return }
            rule?.interrupt(.write)
            issue = "页面或回答已变化，或未能写入。请核对官网和本机记录。"
        }
    }

    func compare() async -> String? {
        let request = revision
        if let sample {
            guard isAvailable, !Task.isCancelled,
                  let report = try? await PageComparison.read(sample, rules: rules, limitToQuestions: rule?.choice == .questions || rule?.choice == .curated),
                  isAvailable, self.sample?.context == sample.context,
                  revision == request, !Task.isCancelled else { return nil }
            return report.title + "\n\n" + report.summary
        }
        guard !closed, !view.isLoading, let url = view.url, site.permits(url) else { return "请先打开官网对话。" }
        do {
            let root = try RecordStore.location.deletingLastPathComponent()
            let store = try FileManager.default.fileExists(atPath: root.path) ? openStore() : nil
            guard let report = try await PageComparison.read(view, site: site, rules: rules, store: store,
                                                             limitToQuestions: rule?.choice == .questions || rule?.choice == .curated,
                                                             isCurrent: { self.revision == request && !self.closed }) else {
                guard request == revision, !closed, !Task.isCancelled else { return nil }
                return "页面发生变化或过长，无法核对。"
            }
            return report.title + "\n\n" + report.summary
        } catch {
            guard request == revision, !closed, !Task.isCancelled else { return nil }
            return "请检查网页和本地资料库后再核对。"
        }
    }

    func shutdown() {
        closed = true
        lastResponder = nil
        stopObserving()
        if let sample { sample.library.detach(site, viewID: sample.context.viewID) }
        view.stopLoading()
        closePopups()
    }

    func closePopups() {
        for window in Array(popups) { window.close() }
        popups.removeAll()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard webView === view, !closed else { return }
        navigating = true
        result = nil
        rule?.documentWillChange()
        revision = UUID()
        lastResponder = nil
        recorder?.invalidateSelection()
        selection = nil
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === view, !closed else { return }
        navigating = false
        lastResponder = nil
        rule?.interrupt(.document)
        issue = "网页进程已退出。请重新载入并确认账号后再开启保存。"
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if webView !== view, owns(webView) {
            webView.window?.title = (webView.url?.host ?? "新窗口") + " · " + Brand.displayName
            return
        }
        guard webView === view, !closed else { return }
        revision = UUID()
        lastResponder = nil
        recorder?.invalidateSelection()
        issue = nil
        host = view.url?.host ?? "无主机名"
        selection = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === view { navigating = false }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        failed(webView, error)
    }

    private func owns(_ candidate: WKWebView) -> Bool {
        !closed && (candidate === view || popups.contains(where: { $0.contentView === candidate }))
    }

    private func allows(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.absoluteString == "about:blank" || (!isSample && url.scheme == "https")
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        owns(webView) && allows(action.request.url) ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: any Error) {
        failed(webView, error)
    }

    private func failed(_ webView: WKWebView, _ error: any Error) {
        guard webView === view, !closed else { return }
        navigating = false
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        revision = UUID()
        lastResponder = nil
        recorder?.invalidateSelection()
        selection = nil
        issue = "官网载入失败。请确认网络，稍后再试。"
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard owns(webView), isAvailable, action.targetFrame == nil, webView.window != nil,
              !webView.isHiddenOrHasHiddenAncestor, allows(action.request.url),
              configuration.websiteDataStore === view.configuration.websiteDataStore else { return nil }
        // WebKit supplies the opener relationship and its storage configuration.
        // The child is never attached to the recorder or the workspace's tab registry.
        let child = WKWebView(frame: NSRect(x: 0, y: 0, width: 620, height: 700), configuration: configuration)
        let popup = NSWindow(contentRect: child.frame, styleMask: [.titled, .closable, .resizable],
                             backing: .buffered, defer: false)
        child.navigationDelegate = self
        child.uiDelegate = self
        popup.contentView = child
        popup.isReleasedWhenClosed = false
        popup.delegate = self
        popup.title = site.rawValue + " · " + Brand.displayName
        popups.append(popup)
        if !isSample {
            popup.center()
            popup.makeKeyAndOrderFront(nil)
        }
        return child
    }

    func webViewDidClose(_ webView: WKWebView) {
        if owns(webView) && webView !== view { webView.window?.close() }
    }

    func windowWillClose(_ notification: Notification) {
        popups.removeAll { $0 === notification.object as? NSWindow }
    }
}
