import AppKit
import SwiftUI

@main
struct Inkmole {
    static func main() {
        let app = NSApplication.shared
        #if PREVIEW
        if let index = CommandLine.arguments.firstIndex(of: "--snapshots") {
            app.setActivationPolicy(.accessory)
            Task {
                do {
                    guard CommandLine.arguments.indices.contains(index + 1) else { exit(2) }
                    let output = URL(filePath: CommandLine.arguments[index + 1], directoryHint: .isDirectory)
                    try PreviewGallery.render(into: output)
                    try await WorkspaceGallery.render(into: output)
                    exit(0)
                } catch {
                    print("Snapshot failed:", error)
                    exit(1)
                }
            }
            app.run()
            return
        }
        #endif
        if let id = Bundle.main.bundleIdentifier,
           let existing = NSRunningApplication.runningApplications(withBundleIdentifier: id)
               .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated }) {
            existing.activate()
            return
        }
        let session = Application()
        app.delegate = session
        withExtendedLifetime(session) { app.run() }
    }
}

final class Application: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private var window: NSWindow?
    private var workbench: Workbench!

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if PREVIEW
        let measuring = CommandLine.arguments.contains("--measure-workspace")
        let reviewing = CommandLine.arguments.contains("--check-window") || measuring
        NSApp.setActivationPolicy(reviewing ? .accessory : .regular)
        #else
        NSApp.setActivationPolicy(.regular)
        #endif
        let minimum = NSSize(width: 800, height: 550)
        let standard = NSSize(width: 1190, height: 780)
        #if PREVIEW
        let demo: AccountDemo?
        do {
            demo = CommandLine.arguments.contains("--accounts") ? try AccountDemo() : nil
        } catch {
            NSApp.terminate(nil)
            return
        }
        let long = CommandLine.arguments.contains("--long-thread")
        let arguments = CommandLine.arguments
        if let demo { workbench = demo.model }
        else if arguments.contains("--study") {
            do { workbench = try SearchStudy.make() }
            catch { NSApp.terminate(nil); return }
        }
        else if long || arguments.contains("--compare") || arguments.contains("--reader") {
            workbench = Workbench(mode: .preview, sample: long ? LongThread.readingSample : PreviewGallery.turns)
        } else {
            do {
                let first = arguments.contains("--first-use")
                workbench = try Bookshop.make(empty: first)
                if arguments.contains("--library") { workbench.library() }
                else if arguments.contains("--recap") { workbench.showRecap() }
                else if !first && !measuring {
                    workbench.visit(.chatGPT)
                    if arguments.contains("--pair") { workbench.beginPair(with: .claude) }
                }
            } catch { NSApp.terminate(nil); return }
        }
        let size = CommandLine.arguments.contains("--compact") ? minimum : standard
        if demo == nil && !long && CommandLine.arguments.contains("--compare") {
            for row in PreviewGallery.turns[4...6] { workbench.toggleComparison(row) }
            workbench.page = .compare
        }
        #else
        let size = standard
        workbench = Workbench(mode: CommandLine.arguments.contains("--offline") ? .offline : .normal)
        #endif
        let window = WorkspaceWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        self.window = window
        window.workbench = workbench
        window.title = Brand.title(workbench.mode)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unifiedCompact
        window.toolbar = NSToolbar(identifier: "Inkmole")
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.delegate = self
        #if PREVIEW
        let content = NSHostingView(rootView: Group {
            if let demo { AccountPreview(demo: demo) }
            else { WorkbenchView(model: workbench) }
        }.frame(minWidth: minimum.width, minHeight: minimum.height))
        #else
        let content = NSHostingView(rootView: WorkbenchView(model: workbench)
            .frame(minWidth: minimum.width, minHeight: minimum.height))
        #endif
        // NSHostingView updates window limits after attachment. Establish the minimum
        // in the hosted content so the next SwiftUI layout cannot reset it to zero.
        content.sizingOptions = [.minSize]
        content.safeAreaRegions = []
        window.contentView = content
        window.contentMinSize = minimum
        window.center()
        buildMenu()
        #if PREVIEW
        if reviewing {
            window.orderFront(nil)
            Task {
                do {
                    if measuring { try await WorkspaceMeasure.run(window, model: workbench) }
                    else { try await WindowReview.run(window, model: workbench, demo: demo) }
                    workbench.close()
                    window.orderOut(nil)
                    exit(0)
                } catch {
                    print("FAIL", error)
                    workbench.close()
                    exit(1)
                }
            }
            return
        }
        #endif
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func buildMenu() {
        let menu = NSMenu()
        func section(_ name: String) -> NSMenu {
            let group = NSMenu(title: name)
            menu.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = group
            return group
        }
        let app = section(Brand.displayName)
        app.addItem(withTitle: Brand.command("about"), action: #selector(about), keyEquivalent: "").target = self
        app.addItem(.separator())
        if workbench.hasWebsites {
            app.addItem(withTitle: Brand.text("settings"), action: #selector(settings), keyEquivalent: ",").target = self
            app.addItem(.separator())
        }
        app.addItem(withTitle: Brand.command("hide"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(.separator())
        app.addItem(withTitle: Brand.command("quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editor = section(Brand.text("edit"))
        for (title, action, key) in [("undo", "undo:", "z"), ("redo", "redo:", "Z"), ("cut", "cut:", "x"),
                                      ("copy", "copy:", "c"), ("paste", "paste:", "v"), ("selectAll", "selectAll:", "a")] {
            editor.addItem(withTitle: Brand.text(title), action: Selector(action), keyEquivalent: key)
        }
        let links = section(Brand.text("go"))
        links.addItem(withTitle: Brand.text("search"), action: #selector(search), keyEquivalent: "K").target = self
        let sidebar = links.addItem(withTitle: Brand.text("sidebar"), action: #selector(toggleSidebar), keyEquivalent: "s")
        sidebar.target = self
        sidebar.keyEquivalentModifierMask = [.command, .control]
        links.addItem(withTitle: Brand.text("next"), action: #selector(nextMatch), keyEquivalent: "g").target = self
        links.addItem(withTitle: Brand.text("previous"), action: #selector(previousMatch), keyEquivalent: "G").target = self
        links.addItem(withTitle: Brand.text("history"), action: #selector(records), keyEquivalent: "0").target = self
        if workbench.hasWebsites {
            links.addItem(withTitle: Brand.text("pair"), action: #selector(pair), keyEquivalent: "").target = self
            for (index, site) in Site.allCases.enumerated() {
                let item = links.addItem(withTitle: site.rawValue, action: #selector(go(_:)), keyEquivalent: "\(index + 1)")
                item.target = self
                item.tag = index
            }
        }
        if workbench.mode == .normal {
            links.addItem(withTitle: Brand.text("back"), action: #selector(back), keyEquivalent: "[").target = self
            links.addItem(withTitle: Brand.text("reload"), action: #selector(reload), keyEquivalent: "r").target = self
        }
        links.addItem(withTitle: Brand.text("compare"), action: #selector(compare), keyEquivalent: "D").target = self
        let windows = section(Brand.text("window"))
        windows.addItem(withTitle: Brand.text("minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: Brand.text("close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = menu
    }

    @objc private func about() {
        var options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: Brand.displayName,
            .credits: NSAttributedString(string: Brand.text("summary"))
        ]
        options[.applicationIcon] = Brand.icon
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    @objc private func pair() { workbench.togglePair(width: window?.contentView?.bounds.width ?? 0) }
    @objc private func settings() { workbench.showingSettings = true }
    @objc private func back() { workbench.currentTab?.view.goBack() }
    @objc private func reload() { workbench.currentTab?.view.reload() }
    @objc private func search() { workbench.search() }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        // Do not navigate a page behind a note, consent dialog, login popup or locked library.
        if menuItem.action != #selector(about) {
            guard let window, !workbench.navigationBlocked, window.attachedSheet == nil,
                  NSApp.keyWindow == nil || NSApp.keyWindow === window else { return false }
        }
        switch menuItem.action {
        case #selector(nextMatch), #selector(previousMatch):
            return workbench.searchingLocal && !workbench.query.isEmpty && workbench.hits.count > 1
        case #selector(pair):
            menuItem.title = Brand.text(workbench.pair == nil ? "pair" : "endPair")
            return workbench.canTogglePair(width: window?.contentView?.bounds.width ?? 0)
        case #selector(back): return workbench.page == .web && !workbench.lookingUp && workbench.currentTab?.view.canGoBack == true
        case #selector(reload): return workbench.page == .web && !workbench.lookingUp && workbench.currentTab != nil
        case #selector(toggleSidebar):
            return workbench.page == .history && !workbench.hits.isEmpty
        default: return true
        }
    }

    @objc private func toggleSidebar() { workbench.sidebarHidden.toggle() }
    @objc private func nextMatch() { workbench.stepMatch(1) }
    @objc private func previousMatch() { workbench.stepMatch(-1) }
    @objc private func records() { workbench.library() }
    @objc private func go(_ sender: NSMenuItem) {
        workbench.switchWebsite(Site.allCases[sender.tag], width: window?.contentView?.bounds.width ?? 0)
    }
    @objc private func compare() { workbench.page = .compare }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { workbench?.close() }
}
