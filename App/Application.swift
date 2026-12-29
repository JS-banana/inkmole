import AppKit
import SwiftUI

@main
struct Inkmole {
    static func main() {
        let app = NSApplication.shared
        #if PREVIEW
        if let index = CommandLine.arguments.firstIndex(of: "--snapshots") {
            app.setActivationPolicy(.accessory)
            do {
                guard CommandLine.arguments.indices.contains(index + 1) else { exit(2) }
                let output = CommandLine.arguments[index + 1]
                try PreviewGallery.render(into: URL(filePath: output, directoryHint: .isDirectory))
                exit(0)
            } catch {
                print("Snapshot failed:", error)
                exit(1)
            }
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
        NSApp.setActivationPolicy(.regular)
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
        workbench = demo?.model ?? Workbench(mode: .preview, sample: long ? LongThread.rows(count: 512) : PreviewGallery.turns)
        let size = CommandLine.arguments.contains("--compact") ? minimum : standard
        if demo == nil && !long && CommandLine.arguments.contains("--compare") {
            for row in PreviewGallery.turns[4...6] { workbench.toggleComparison(row) }
            workbench.page = .compare
        }
        #else
        let size = standard
        workbench = Workbench(mode: CommandLine.arguments.contains("--offline") ? .offline : .normal)
        #endif
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        self.window = window
        window.title = Brand.title(workbench.mode)
        window.isReleasedWhenClosed = false
        window.delegate = self
        #if PREVIEW
        let content = NSHostingView(rootView: Group {
            if let demo { AccountPreview(demo: demo) }
            else { WorkbenchView(model: workbench) }
        })
        #else
        let content = NSHostingView(rootView: WorkbenchView(model: workbench))
        #endif
        content.sizingOptions = []
        window.contentView = content
        window.contentMinSize = minimum
        window.center()
        buildMenu()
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
        if workbench.mode == .normal {
            for (index, site) in Site.allCases.enumerated() {
                let item = links.addItem(withTitle: site.rawValue, action: #selector(go(_:)), keyEquivalent: "\(index + 1)")
                item.target = self
                item.tag = index
            }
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

    @objc private func search() { workbench.library(search: true) }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(nextMatch), #selector(previousMatch):
            return workbench.page == .history && !workbench.query.isEmpty && workbench.hits.count > 1
        case #selector(toggleSidebar):
            return workbench.page == .history && !workbench.hits.isEmpty
        default: return true
        }
    }

    @objc private func toggleSidebar() { workbench.sidebarHidden.toggle() }
    @objc private func nextMatch() { workbench.stepMatch(1) }
    @objc private func previousMatch() { workbench.stepMatch(-1) }
    @objc private func records() { workbench.library() }
    @objc private func go(_ sender: NSMenuItem) { workbench.show(Site.allCases[sender.tag]) }
    @objc private func compare() { workbench.page = .compare }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { workbench?.close() }
}
