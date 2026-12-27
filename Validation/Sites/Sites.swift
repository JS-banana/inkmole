import AppKit
import WebKit

enum Site: String, CaseIterable {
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
        guard current.scheme == "https", current.host == url.host, current.port == nil else { return false }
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

    func open() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: profileID)
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1100, height: 740), configuration: config)
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: url))
        return view
    }
}

@main
struct Sites {
    static func main() {
        let app = NSApplication.shared
        if CommandLine.arguments.contains("--check") {
            app.setActivationPolicy(.accessory)
            Task {
                do {
                    let rules = try SiteRules.load(Bundle.main.url(forResource: "Rules", withExtension: "json")!)
                    try checkRecordStore()
                    try await checkExamples(rules: rules)
                    try await checkNewQuestions(rules: rules)
                    exit(0)
                } catch {
                    print("FAIL", error)
                    exit(1)
                }
            }
            app.run()
            return
        }
        if let id = Bundle.main.bundleIdentifier,
           let existing = NSRunningApplication.runningApplications(withBundleIdentifier: id)
               .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated }) {
            existing.activate()
            return
        }
        let session = Session()
        app.delegate = session
        withExtendedLifetime(session) { app.run() }
    }
}

final class Session: NSObject, NSApplicationDelegate, WKUIDelegate, WKNavigationDelegate, NSWindowDelegate {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1130, height: 782),
        styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
    private let holder = NSView()
    private let results = NSTextField(labelWithString: "未开启本地保存")
    private lazy var library = LocalLibrary()
    private lazy var records = Result { try RecordStore(url: RecordStore.location) }
    private let enabled = NSButton(checkboxWithTitle: "保存新问答", target: nil, action: nil)
    private var observers: [Site: Task<Void, Never>] = [:]
    private var recorders: [Site: LiveRecorder] = [:]
    private var summaries: [String] = []
    private let sites: [Site] = {
        if let index = CommandLine.arguments.firstIndex(of: "--site"),
           let name = CommandLine.arguments.dropFirst(index + 1).first, let site = Site(rawValue: name) { return [site] }
        return Site.allCases
    }()
    private lazy var tabs = NSSegmentedControl(labels: sites.map(\.rawValue), trackingMode: .selectOne,
                                          target: nil, action: nil)
    private var pages: [WKWebView] = []
    private var popups: [NSWindow] = []
    private var active: WKWebView { pages[tabs.selectedSegment] }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        let menu = NSMenu()
        let actions = NSMenu()
        let edit = NSMenu(title: "编辑")
        menu.addItem(withTitle: "AmberKeeper Dev", action: nil, keyEquivalent: "").submenu = actions
        menu.addItem(withTitle: "编辑", action: nil, keyEquivalent: "").submenu = edit
        actions.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        actions.addItem(withTitle: "退出验证", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for (title, action, key) in [("撤销", "undo:", "z"), ("剪切", "cut:", "x"), ("复制", "copy:", "c"),
                                      ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        NSApp.mainMenu = menu
        if CommandLine.arguments.contains("--offline") {
            library.show(offline: true)
            NSApp.activate()
            return
        }
        tabs.target = self
        tabs.action = #selector(switchSite)
        tabs.selectedSegment = 0
        let reload = NSButton(title: "重新载入", target: self, action: #selector(refresh))
        let back = NSButton(title: "返回", target: self, action: #selector(previous))
        let notice = NSTextField(labelWithString: "独立登录 · 重启保留")
        notice.textColor = .secondaryLabelColor
        enabled.target = self
        enabled.action = #selector(toggleCheck)
        let libraryButton = NSButton(title: "本地记录", target: self, action: #selector(showRecords))
        let compare = NSButton(title: "核对本页", target: self, action: #selector(comparePage(_:)))
        let bar = NSStackView(views: [tabs, back, reload, NSView(), notice, enabled, compare, libraryButton])
        results.lineBreakMode = .byTruncatingTail
        let content = window.contentView!
        for view in [bar, results, holder] {
            content.addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: content.topAnchor, constant: 9),
            bar.leftAnchor.constraint(equalTo: content.leftAnchor, constant: 14),
            bar.rightAnchor.constraint(equalTo: content.rightAnchor, constant: -14),
            results.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            results.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            results.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 7),
            holder.topAnchor.constraint(equalTo: results.bottomAnchor, constant: 8),
            holder.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            holder.leftAnchor.constraint(equalTo: content.leftAnchor),
            holder.rightAnchor.constraint(equalTo: content.rightAnchor)
        ])
        window.minSize = NSSize(width: 810, height: 540)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        pages = sites.map { site in
            let view = site.open()
            view.uiDelegate = self
            view.navigationDelegate = self
            view.autoresizingMask = [.width, .height]
            return view
        }
        summaries = Array(repeating: "未开启本地保存", count: sites.count)
        switchSite()
        NSApp.activate()
    }

    @objc private func showRecords() { library.show(offline: false) }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func update(_ index: Int, _ status: String) {
        summaries[index] = status
        if index == tabs.selectedSegment { results.stringValue = status }
    }

    private var rulesFile: URL {
        let arguments = CommandLine.arguments
        var file = Bundle.main.url(forResource: "Rules", withExtension: "json")!
        if let offset = arguments.firstIndex(of: "--rules"),
           let path = arguments.dropFirst(offset + 1).first {
            file = URL(filePath: path)
        }
        return file
    }

    @objc private func comparePage(_ sender: NSButton) {
        let view = active
        let site = sites[tabs.selectedSegment]
        let url = view.url
        sender.isEnabled = false
        Task {
            defer { sender.isEnabled = true }
            let alert = NSAlert()
            alert.messageText = "请打开要核对的官网会话"
            alert.informativeText = "只核对当前页已显示的问答，不补录历史。"
            do {
                if let url, site.permits(url) {
                    let path = try RecordStore.location.deletingLastPathComponent().path
                    let store = try FileManager.default.fileExists(atPath: path) ? records.get() : nil
                    if let report = try await PageComparison.read(view, site: site,
                                                                   rules: SiteRules.load(rulesFile), store: store) {
                        alert.messageText = report.title
                        alert.informativeText = report.summary + "\n本次核对不会写入记录。"
                    } else {
                        alert.messageText = "无法核对本页"
                        alert.informativeText = "页面未就绪或内容过长，请确认页面加载完毕。"
                    }
                }
            } catch {
                alert.messageText = "无法核对本页"
                alert.informativeText = "请检查页面、站点规则和本地资料库。"
            }
            guard view === active, view.url == url else { return }
            alert.addButton(withTitle: "好")
            alert.beginSheetModal(for: window, completionHandler: nil)
        }
    }

    @objc private func toggleCheck() {
        let index = tabs.selectedSegment
        let site = sites[index]
        let view = pages[index]
        observers.removeValue(forKey: site)?.cancel()
        recorders.removeValue(forKey: site)?.stop(view)
        guard enabled.state == .on else {
            update(index, "未开启本地保存")
            return
        }
        let file = rulesFile
        update(index, "正在检查本地规则")
        observers[site] = Task { [weak self] in
            guard let self else { return }
            var failure = "规则校验失败，请修正后重新开启。"
            do {
                let rules = try SiteRules.load(file)
                try await checkExamples(rules: rules)
                try Task.checkCancellation()
                failure = "资料库不可用，已暂停保存。请检查聊天数据位置和权限。"
                let recorder = try LiveRecorder(site: site, rules: rules, store: records.get())
                recorders[site] = recorder
                while !Task.isCancelled {
                    failure = "本轮无法保存，请检查页面状态或资料库后重新开启。"
                    do {
                        let status = try await recorder.poll(view)
                        if summaries[index] != status { update(index, status) }
                    } catch let error as NSError where error.domain == WKError.errorDomain {
                        update(index, "网页切换中，等待恢复")
                    }
                    try await Task.sleep(for: .milliseconds(350))
                }
            } catch {
                guard !Task.isCancelled else { return }
                recorders.removeValue(forKey: site)?.stop(view)
                observers[site] = nil
                if tabs.selectedSegment == index { enabled.state = .off }
                update(index, failure)
            }
        }
    }

    @objc private func switchSite() {
        holder.subviews.forEach { $0.removeFromSuperview() }
        holder.addSubview(active)
        active.frame = holder.bounds
        window.makeFirstResponder(active)
        let selected = sites[tabs.selectedSegment]
        enabled.state = observers[selected] == nil ? .off : .on
        results.stringValue = summaries[tabs.selectedSegment]
        updateTitle(active)
    }

    private func updateTitle(_ page: WKWebView) {
        let host = page.url?.host ?? "正在连接"
        page.window?.title = "AmberKeeper Dev · 持久登录  ·  \(host)"
    }

    @objc private func refresh() { active.reload() }
    @objc private func previous() { active.goBack() }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { updateTitle(webView) }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, url.scheme == "https" || url.absoluteString == "about:blank" else {
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: any Error) {
        let code = (error as NSError).code
        if code != NSURLErrorCancelled {
            webView.window?.title = "AmberKeeper v2 · 加载失败 \(code)"
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard action.targetFrame == nil, webView.window != nil else { return nil }
        let child = WKWebView(frame: NSRect(x: 0, y: 0, width: 620, height: 700), configuration: configuration)
        let popup = NSWindow(contentRect: child.frame, styleMask: [.titled, .closable, .resizable],
                             backing: .buffered, defer: false)
        child.navigationDelegate = self
        child.uiDelegate = self
        popup.contentView = child
        popup.isReleasedWhenClosed = false
        popup.delegate = self
        popups.append(popup)
        popup.center()
        popup.makeKeyAndOrderFront(nil)
        return child
    }

    func webViewDidClose(_ webView: WKWebView) {
        if popups.contains(where: { $0 === webView.window }) { webView.window?.close() }
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === window {
            observers.values.forEach { $0.cancel() }
            NSApp.terminate(nil)
        }
        popups.removeAll { $0 === notification.object as? NSWindow }
    }
}
