import Observation
import WebKit

@MainActor @Observable
final class BrowserTab: NSObject, WKUIDelegate, WKNavigationDelegate, NSWindowDelegate {
    let site: Site
    let view: WKWebView
    private(set) var host: String
    private(set) var scope: Retention = .off
    private(set) var status = "未开启本地保存"
    private(set) var selection: LocalTurn?
    var issue: String?

    @ObservationIgnored private var revision = UUID()
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var recorder: LiveRecorder?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var popups: [NSWindow] = []
    @ObservationIgnored private let openStore: () throws -> RecordStore
    @ObservationIgnored private let didChange: () -> Void

    init(site: Site, destination: URL?, openStore: @escaping () throws -> RecordStore, didChange: @escaping () -> Void) {
        self.site = site
        self.view = site.open(at: destination)
        self.host = site.url.host ?? site.rawValue
        self.openStore = openStore
        self.didChange = didChange
        super.init()
        view.navigationDelegate = self
        view.uiDelegate = self
    }

    private var rules: SiteRules {
        get throws {
            guard let url = Bundle.main.url(forResource: "Rules", withExtension: "json") else {
                throw NSError(domain: "Missing rules", code: 1)
            }
            return try SiteRules.load(url)
        }
    }

    func configure(_ value: Retention) {
        guard !closed, scope != value else { return }
        disable()
        guard value != .off else { return }
        do {
            let observer = try LiveRecorder(site: site, rules: rules, store: openStore(), retention: value)
            recorder = observer
            scope = value
            status = "正在准备保存…"
            task = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    do {
                        let message = try await observer.poll(self.view)
                        guard !Task.isCancelled, self.recorder === observer else { return }
                        if self.status != message {
                            self.status = message
                            self.didChange()
                        }
                        self.selection = observer.selectable(at: self.view.url)
                    } catch let error as NSError where error.domain == WKError.errorDomain {
                        guard !Task.isCancelled else { return }
                        self.status = "网页切换中，正在重新确认"
                        self.selection = nil
                    } catch {
                        guard !Task.isCancelled else { return }
                        self.disable()
                        self.issue = "未能确认这轮记录，已停止保存。请检查网页和资料库后重新开启。"
                        return
                    }
                    do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                }
            }
        } catch {
            issue = "无法开启保存。请在本地记录中检查资料库，并确认站点规则。"
        }
    }

    private func disable() {
        revision = UUID()
        task?.cancel()
        task = nil
        recorder?.stop()
        recorder = nil
        selection = nil
        scope = .off
        status = "未开启本地保存"
    }

    func keep(_ id: String) async {
        guard let recorder else { return }
        do {
            try await recorder.keep(id: id, in: view)
            guard self.recorder === recorder else { return }
            selection = nil
            status = "已保留为精选回答"
            didChange()
        } catch {
            guard self.recorder === recorder else { return }
            selection = recorder.selectable(at: view.url)
            issue = "页面或回答已变化，或未能写入。请核对官网和本地记录。"
        }
    }

    func compare() async -> String? {
        let request = revision
        guard !closed, !view.isLoading, let url = view.url, site.permits(url) else { return "请先打开官网对话。" }
        do {
            let root = try RecordStore.location.deletingLastPathComponent()
            let store = try FileManager.default.fileExists(atPath: root.path) ? openStore() : nil
            guard let report = try await PageComparison.read(view, site: site, rules: rules, store: store,
                                                             limitToQuestions: scope == .questions || scope == .curated,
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
        disable()
        view.stopLoading()
        for window in Array(popups) { window.close() }
        popups.removeAll()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard webView === view else { return }
        revision = UUID()
        recorder?.invalidateSelection()
        selection = nil
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === view, !closed else { return }
        disable()
        issue = "网页进程已退出。请重新载入并确认账号后再开启保存。"
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard webView === view else { return }
        revision = UUID()
        recorder?.invalidateSelection()
        host = view.url?.host ?? "正在载入"
        selection = nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, url.scheme == "https" || url.absoluteString == "about:blank" else {
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: any Error) {
        guard webView === view, (error as NSError).code != NSURLErrorCancelled else { return }
        revision = UUID()
        recorder?.invalidateSelection()
        selection = nil
        issue = "官网载入失败。请确认网络，稍后再试。"
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard !closed, action.targetFrame == nil, webView.window != nil else { return nil }
        let child = WKWebView(frame: NSRect(x: 0, y: 0, width: 620, height: 700), configuration: configuration)
        let popup = NSWindow(contentRect: child.frame, styleMask: [.titled, .closable, .resizable],
                             backing: .buffered, defer: false)
        child.navigationDelegate = self
        child.uiDelegate = self
        popup.contentView = child
        popup.isReleasedWhenClosed = false
        popup.delegate = self
        popup.center()
        popup.makeKeyAndOrderFront(nil)
        popups.append(popup)
        return child
    }

    func webViewDidClose(_ webView: WKWebView) {
        if popups.contains(where: { $0 === webView.window }) { webView.window?.close() }
    }

    func windowWillClose(_ notification: Notification) {
        popups.removeAll { $0 === notification.object as? NSWindow }
    }
}
