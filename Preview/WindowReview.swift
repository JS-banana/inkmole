import AppKit
import SwiftUI
import WebKit

/// Runs only in Inkmole Preview. Exercise the mounted AppKit window without
/// desktop capture, synthesized key events or any access to a development tab.
enum WindowReview {
    struct Failure: Error {
        let check: String
    }

    private static func check(_ ok: Bool, _ label: String) throws {
        guard ok else { throw Failure(check: label) }
        print("PASS", label)
    }

    static func settle(_ window: NSWindow, _ ready: () -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(8)
        repeat {
            try await Task.sleep(for: .milliseconds(35))
            window.contentView?.layoutSubtreeIfNeeded()
            if ready() { return }
        } while .now < limit
        throw Failure(check: "Mounted window did not settle")
    }

    static func run(_ window: WorkspaceWindow, model: Workbench, demo: AccountDemo?) async throws {
        guard model.mode == .preview, window.workbench === model, let content = window.contentView,
              Bundle.main.bundleIdentifier == "com.amberkeeper.macos.preview" else { throw Failure(check: "Preview only") }
        try await settle(window) { content.window === window && content.bounds.width >= 800 }
        try check(window.title == Brand.title(.preview) && window.standardWindowButton(.closeButton) != nil &&
                  window.contentMinSize == NSSize(width: 800, height: 550), "AppKit window, system controls and minimum size")
        try checkMenu(model)
        if let demo {
            @Bindable var selection = demo
            let travel = $selection.travelSelection
            let work = $selection.workSelection
            model.query = "旧书店"
            try check(model.hits.count == 1 && model.browsers.isEmpty, "Only the selected sample account is visible")
            work.wrappedValue = false
            try check(model.query == "旧书店" && !work.wrappedValue, "The current space keeps the active search")
            travel.wrappedValue = true
            try check(travel.wrappedValue && model.hits.isEmpty && model.history.rows.count == 3,
                      "Travel withdraws the other profile's hit")
            work.wrappedValue = true
            try check(work.wrappedValue && !travel.wrappedValue && model.query.isEmpty && model.history.rows.count == 3,
                      "Work space resets local search")
            demo.lock()
            try await settle(window) { demo.locked && model.history.rows.isEmpty }
            travel.wrappedValue = true
            work.wrappedValue = false
            try check(demo.locked && work.wrappedValue && !travel.wrappedValue && model.history.rows.isEmpty,
                      "Stale picker updates cannot reopen or switch a locked sample")
            try check(model.hits.isEmpty && model.browsers.isEmpty && !canUseSearchMenu(), "Lock removes local access and disables book commands")
            return
        }
        if CommandLine.arguments.contains("--library") {
            try await reviewManagement(window, model)
            return
        }
        if model.page == .recap {
            try await reviewTimeline(window, model)
            return
        }
        if model.pair != nil {
            try await reviewPair(window, model)
            return
        }
        if model.page == .compare {
            try check(model.browsers.isEmpty && model.comparison.ids.count == 3 && content.bounds.width == 800,
                      "Narrow saved comparison is separate from web pages")
            return
        }
        if CommandLine.arguments.contains("--study") {
            try check(model.history.threads.count == 60 && model.browsers.isEmpty && !model.hasWebsites,
                      "Sixty local-only conversations include all three services")
            model.query = "旧木桌"
            try await settle(window) { !model.searching }
            try check(model.hits.count == 3, "The recall phrase has three real distractor-set matches")
            return
        }
        if !model.hasWebsites {
            let long = CommandLine.arguments.contains("--long-thread")
            model.query = long ? "钥匙" : "雨"
            try await settle(window) { !model.searching }
            try check(model.browsers.isEmpty && !model.hits.isEmpty, "Reader-only window has local matches and no websites")
            if long, let first = model.hits.first {
                try check(model.history.position(of: first.turn) == 511 && first.thread.turns.count == 512,
                          "Long answer resolves to turn 511 of 512")
            }
            return
        }
        if model.page == .start {
            try check(model.browsers.isEmpty && model.history.rows.isEmpty && model.recording.all.allSatisfy { $0.choice == .off },
                      "First use opens neither pages nor recording")
            return
        }
        guard let tab = model.currentTab, let sample = tab.sample, tab.site == .chatGPT,
              !tab.view.configuration.websiteDataStore.isPersistent else { throw Failure(check: "Isolated sample only") }
        let web = tab.view
        for frame in [NSSize(width: 1190, height: 780), NSSize(width: 800, height: 550)] {
            window.setContentSize(frame)
            try await settle(window) {
                web.window === window && !web.isHidden && !web.isLoading && web.url?.absoluteString == "about:blank" &&
                    web.bounds.width == frame.width && web.bounds.height == frame.height - 48
            }
            try check(content.bounds.size == frame && sample.library.isCurrent(sample.context),
                      "Single mounted page at \(Int(frame.width)) × \(Int(frame.height)) with a 48 pt toolbar")
            _ = try await web.evaluateJavaScript("""
                window.reviewComposer = document.querySelector('[data-composer]');
                reviewComposer.value = '只在原网页的半句草稿';
                reviewComposer.setSelectionRange(2, 5); true
                """)
            model.search()
            model.query = "周六"
            guard let hit = model.hits.first(where: { $0.thread.id.remote == "weekend" }) else {
                throw Failure(check: "Expected the weekend conversation")
            }
            model.readHit(hit.id)
            try await settle(window) { frame.width == 800 ? web.isHidden : web.frame.width == 870 }
            try check(model.lookupTurn == hit.id && model.currentTab === tab && model.browsers.count == 1,
                      "The local reference changes geometry, never the website")
            model.escapeLookup(composing: false)
            try await settle(window) { !web.isHidden && web.frame.width == frame.width }
            let intact = try await web.evaluateJavaScript("""
                reviewComposer === document.querySelector('[data-composer]') &&
                reviewComposer.value === '只在原网页的半句草稿' &&
                reviewComposer.selectionStart === 2 && reviewComposer.selectionEnd === 5
                """)
            try check(intact as? Bool == true && sample.library.isCurrent(sample.context),
                      "The same mounted editor keeps both endpoints of its selection")
        }
    }

    private static var commands: [NSMenuItem] {
        NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] } ?? []
    }

    private static func canUseSearchMenu() -> Bool {
        guard let item = commands.first(where: { $0.title == Brand.text("search") }),
              let target = item.target as? NSMenuItemValidation else { return false }
        return target.validateMenuItem(item)
    }

    private static func checkMenu(_ model: Workbench) throws {
        let menu = commands
        try check(canUseSearchMenu(), "The unobstructed window accepts local search commands")
        try check(menu.contains { $0.title == Brand.command("about") } &&
                  menu.contains { $0.title == Brand.command("quit") && $0.keyEquivalent == "q" } &&
                  menu.contains { $0.title == Brand.text("search") && $0.keyEquivalent.lowercased() == "k" } &&
                  menu.contains { $0.title == Brand.text("history") && $0.keyEquivalent == "0" } &&
                  menu.contains { $0.title == Brand.text("compare") && $0.keyEquivalent.lowercased() == "d" },
                  "Localized app, search, book and comparison commands are installed")
        let sites = menu.filter { ["1","2","3"].contains($0.keyEquivalent) }
        let settings = menu.contains { $0.keyEquivalent == "," && $0.title == Brand.text("settings") }
        try check(sites.map(\.title) == (model.hasWebsites ? Site.allCases.map(\.rawValue) : []) &&
                  settings == model.hasWebsites && !menu.contains { $0.title == Brand.text("reload") },
                  "Only a website sample offers site shortcuts, never a live reload")
    }

    private static func reviewPair(_ window: WorkspaceWindow, _ model: Workbench) async throws {
        guard let left = model.browsers[.chatGPT], let right = model.browsers[.claude],
              let a = left.sample, let c = right.sample else { throw Failure(check: "Missing isolated pair") }
        let first = left.view, second = right.view
        try await settle(window) {
            first.window === window && second.window === window && first.frame.width == 594 &&
            second.frame.width == 595 && !first.isLoading && !second.isLoading &&
            first.url?.absoluteString == "about:blank" && second.url?.absoluteString == "about:blank"
        }
        try check(first.frame.height == 694 && first.frame.maxX + 1 == second.frame.minX &&
                  first.superview === second.superview, "Paired native columns reserve one divider and two source labels")
        _ = try await first.evaluateJavaScript("window.leftEditor = document.querySelector('[data-composer]'); leftEditor.setSelectionRange(2,4); true")
        _ = try await second.evaluateJavaScript("window.rightEditor = document.querySelector('[data-composer]'); true")
        model.interact(with: right)
        model.search()
        try await settle(window) { first.isHidden && !second.isHidden && second.frame.width == 870 }
        try check(model.lookupOrigin == .claude, "Local lookup takes the right-hand return point")
        model.escapeLookup(composing: false)
        try await settle(window) { !first.isHidden && second.frame.width == 595 && second.frame.height == 694 }
        window.setContentSize(NSSize(width: 800, height: 550))
        try await settle(window) { first.isHidden && !second.isHidden && second.frame.width == 800 }
        model.switchWebsite(.chatGPT, width: 800)
        try await settle(window) { !first.isHidden && second.isHidden && first.frame.width == 800 }
        window.setContentSize(NSSize(width: 1190, height: 780))
        try await settle(window) { !first.isHidden && !second.isHidden && second.frame.width == 595 }
        let leftIntact = try await first.evaluateJavaScript("""
            leftEditor === document.querySelector('[data-composer]') && leftEditor.selectionStart === 2 &&
            leftEditor.selectionEnd === 4 && leftEditor.value === '再短一点，把周六留下。'
            """)
        let rightIntact = try await second.evaluateJavaScript("""
            rightEditor === document.querySelector('[data-composer]') && rightEditor.innerText === '我想邀请外婆来剪彩，'
            """)
        try check(a.library.isCurrent(a.context) && c.library.isCurrent(c.context) &&
                  leftIntact as? Bool == true && rightIntact as? Bool == true,
                  "Width changes restore the two documents, drafts, selection and original authorizations")
        model.endPair()
        try await settle(window) { first.frame.width == 1190 && second.isHidden }
        try check(model.currentTab === left && second.window === window, "The last active column stays on screen")
    }

    private static func reviewTimeline(_ window: WorkspaceWindow, _ model: Workbench) async throws {
        let entries = model.recapEntries
        try check(entries.count == 4 && model.browsers.isEmpty, "Recap opens independently of website views")
        guard let entry = entries.first(where: { $0.site == "Claude" }) else { throw Failure(check: "Missing origin") }
        model.recap.mineOnly = true
        window.setContentSize(NSSize(width: 800, height: 550))
        try await settle(window) { model.recapEntries.allSatisfy { $0.answer == nil } && window.contentView?.bounds.width == 800 }
        model.followReference(entry.id)
        try await settle(window) { model.page == .history && model.returnedTurn == entry.id }
        try check(model.selected == entry.id && model.browsers.isEmpty, "Recap opens the precise original locally")
        model.showRecap()
        try check(model.recapAnchor == entry.id && model.recap.mineOnly, "Recap keeps selection and display filter")
        let before = model.recap.note
        model.editNote = model.recap.edit
        try await settle(window) { window.attachedSheet != nil }
        try check(!canUseSearchMenu(), "Menu navigation cannot discard an unconfirmed note")
        model.editNote = nil
        try await settle(window) { window.attachedSheet == nil }
        try check(before == model.recap.note && model.history.rows.count == 14, "Canceling a mounted postscript sheet changes no data")
    }

    private static func reviewManagement(_ window: WorkspaceWindow, _ model: Workbench) async throws {
        window.setContentSize(NSSize(width: 800, height: 550))
        guard let item = model.history.rows.first(where: { $0.conversation == "weekend" }) else {
            throw Failure(check: "Missing library sample")
        }
        model.beginExport(item.key)
        try await settle(window) { window.attachedSheet != nil }
        guard let request = model.exportRequest, let sheet = window.attachedSheet else { throw Failure(check: "No export sheet") }
        try check(sheet.frame.width <= 800 && sheet.frame.height < 525, "Full export preview fits the smallest window")
        let choice = ExportChoice(target: .conversation(item.key), role: .answers, format: .jsonl)
        guard let document = try model.exportPreview(choice, for: request) else { throw Failure(check: "No preview") }
        let count = try model.verifyExport(document, for: request)
        try check(count == document.text.utf8.count && document.count == 3 && !document.text.contains(item.prompt),
                  "Mounted library verifies a temporary answer-only file against exact preview bytes")
        model.exportRequest = nil
        try await settle(window) { window.attachedSheet == nil }
        model.askRemoval(.conversation(item.key))
        guard let removal = model.requestRemoval else { throw Failure(check: "No removal confirmation") }
        // Exercise the withdrawal and restoration logic directly, independently of button presses.
        model.confirmRemoval(removal)
        model.showingTrash = true
        try await settle(window) { window.attachedSheet != nil && model.trashItems.count == 1 }
        try check(model.recapEntries.count == 3 && model.history.thread(item.key) == nil,
                  "The mounted trash sheet is scoped to the missing conversation")
        model.restore(model.trashItems[0])
        model.showingTrash = false
        try await settle(window) { window.attachedSheet == nil }
        try check(model.history.turn(item.reference) == item && model.recapEntries.count == 4 && model.browsers.isEmpty,
                  "Restoring the thread recovers the original local references without opening a page")
    }
}
