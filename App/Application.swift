import AppKit
import SwiftUI

@main
struct AmberKeeper {
    static func main() {
        let app = NSApplication.shared
        #if PREVIEW
        if let index = CommandLine.arguments.firstIndex(of: "--snapshots") {
            app.setActivationPolicy(.accessory)
            do {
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

final class Application: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow?
    private var workbench: Workbench!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        #if PREVIEW
        workbench = Workbench(mode: .preview, sample: PreviewGallery.turns)
        #else
        workbench = Workbench(mode: CommandLine.arguments.contains("--offline") ? .offline : .normal)
        #endif
        let title = workbench.mode == .preview ? "AmberKeeper · 示例资料库" :
            workbench.mode == .offline ? "AmberKeeper · 离线阅读" : "AmberKeeper Dev"
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1190, height: 780),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        self.window = window
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self
        let content = NSHostingView(rootView: WorkbenchView(model: workbench))
        content.sizingOptions = []
        window.contentView = content
        window.contentMinSize = NSSize(width: 800, height: 550)
        window.center()
        buildMenu()
        if let image = AmberMark.image { NSApp.applicationIconImage = image }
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
        let app = section("AmberKeeper")
        app.addItem(withTitle: "隐藏 AmberKeeper", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "退出 AmberKeeper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editor = section("编辑")
        for (title, action, key) in [("撤销", "undo:", "z"), ("重做", "redo:", "Z"), ("剪切", "cut:", "x"),
                                      ("复制", "copy:", "c"), ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            editor.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        let links = section("前往")
        links.addItem(withTitle: "搜索本地记录", action: #selector(search), keyEquivalent: "K").target = self
        links.addItem(withTitle: "本地记录", action: #selector(records), keyEquivalent: "0").target = self
        if workbench.mode == .normal {
            for (index, site) in Site.allCases.enumerated() {
                let item = links.addItem(withTitle: site.rawValue, action: #selector(go(_:)), keyEquivalent: "\(index + 1)")
                item.target = self
                item.tag = index
            }
        }
        links.addItem(withTitle: "对比台", action: #selector(compare), keyEquivalent: "D").target = self
        let windows = section("窗口")
        windows.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = menu
    }

    @objc private func search() { workbench.library(search: true) }
    @objc private func records() { workbench.library() }
    @objc private func go(_ sender: NSMenuItem) { workbench.show(Site.allCases[sender.tag]) }
    @objc private func compare() { workbench.page = .compare }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { workbench?.close() }
}
