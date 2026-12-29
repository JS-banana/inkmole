import SwiftUI
import WebKit

/// Render actual SwiftUI and the nonpersistent sample pages at their laid-out bounds.
/// Detached NSHostingView.cacheDisplay alone omits WebKit's separate rendering process.
/// These are 1× content renders; system title buttons and live focus are checked in a window.
enum WorkspaceGallery {
    enum Failure: Error { case render, timeout }

    static func render(into directory: URL) async throws {
        let model = try Bookshop.make()
        defer { model.close() }
        try await capture(model, name: "start", directory: directory, small: true)
        model.visit(.chatGPT)
        try await capture(model, name: "chat", directory: directory)
        try await capture(model, name: "chat-small", directory: directory, small: true, dark: true)
        model.search()
        model.query = "周六"
        try await capture(model, name: "lookup", directory: directory)
        guard let target = model.hits.first(where: { $0.thread.id.remote == "weekend" }) else { throw Failure.render }
        model.readHit(target.id)
        try await capture(model, name: "lookup-reader", directory: directory)
        try await capture(model, name: "lookup-small", directory: directory, small: true, dark: true)
        model.escapeLookup(composing: false)
        model.clearFilters()
        model.beginPair(with: .claude)
        try await capture(model, name: "split", directory: directory)
        guard let right = model.browsers[.claude] else { throw Failure.render }
        model.interact(with: right)
        model.recording[.claude].pause()
        try await capture(model, name: "split-dark", directory: directory, dark: true)
        try await capture(model, name: "split-small", directory: directory, small: true)
        model.recording[.claude].resume()
        model.endPair()
        model.visit(.claude)
        try await capture(model, name: "chat-claude", directory: directory, dark: true, contrast: true)
        model.library()
        try await capture(model, name: "bookshop", directory: directory)
        try await reviewArchive(directory)
        model.showRecap()
        try await capture(model, name: "recap", directory: directory)
        model.recap.mineOnly = true
        try await capture(model, name: "recap-mine", directory: directory)
        try await capture(model, name: "recap-small", directory: directory, small: true, dark: true, contrast: true)
        model.recap.mineOnly = false
        if let entry = model.recapEntries.first(where: { $0.site == "Claude" }) {
            model.followReference(entry.id)
            try await capture(model, name: "recap-origin", directory: directory, small: true)
        }
        let empty = try Bookshop.make(empty: true)
        empty.showRecap()
        try await capture(empty, name: "recap-empty", directory: directory, small: true)
        empty.close()
    }

    private static func reviewArchive(_ directory: URL) async throws {
        let model = try Bookshop.make()
        defer { model.close() }
        model.library()
        guard let item = model.history.rows.first(where: { $0.conversation == "weekend" && $0.state == "kept" }),
              let other = model.history.rows.first(where: { $0.conversation == "postcard" }) else { throw Failure.render }
        model.toggleComparison(other)
        model.toggleComparison(item)
        model.chooseSample(item)
        model.askRemoval(.answer(item.reference))
        guard let answer = model.requestRemoval else { throw Failure.render }
        model.confirmRemoval(answer)
        model.focus(model.history.turn(item.reference)!)
        try await capture(model, name: "removed-answer", directory: directory, small: true)
        model.page = .compare
        try await capture(model, name: "removed-choice", directory: directory, small: true)
        model.library()
        model.askRemoval(.conversation(item.key))
        guard let whole = model.requestRemoval else { throw Failure.render }
        model.confirmRemoval(whole)
        model.showRecap()
        try await capture(model, name: "removed-thread", directory: directory)
        guard let archived = model.trashItems.first else { throw Failure.render }
        model.restore(archived)
        try await capture(model, name: "restored-thread", directory: directory)
    }

    static func capture(_ model: Workbench, name: String, directory: URL, small: Bool = false,
                        dark: Bool = false, contrast: Bool = false) async throws {
        guard model.mode == .preview, model.browsers.values.allSatisfy(\.isSample) else { throw Failure.render }
        let size = small ? CGSize(width: 800, height: 550) : CGSize(width: 1190, height: 780)
        let content = WorkbenchView(model: model, forceContrast: contrast).frame(width: size.width, height: size.height)
            .environment(\.colorScheme, dark ? .dark : .light)
        let host = NSHostingView(rootView: content)
        host.frame = NSRect(origin: .zero, size: size)
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        // ScrollViewReader needs a window for programmatic origin/lookup jumps.
        let window = model.lookupTurn != nil || model.returnedTurn != nil
            ? NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false) : nil
        window?.appearance = host.appearance
        window?.isReleasedWhenClosed = false
        window?.contentView = host
        defer { window?.contentView = nil }
        host.layoutSubtreeIfNeeded()
        // Let SwiftUI apply initial scroll requests before drawing the visible page.
        try await Task.sleep(for: .milliseconds(55))
        host.layoutSubtreeIfNeeded()
        let limit = ContinuousClock.now + .seconds(8)
        var images: [(NSImage, NSRect)] = []
        for tab in model.browsers.values where !tab.view.isHidden && tab.view.isDescendant(of: host) {
            let view = tab.view
            view.appearance = host.appearance
            repeat {
                try await Task.sleep(for: .milliseconds(40))
                guard .now < limit else { throw Failure.timeout }
                host.layoutSubtreeIfNeeded()
                if !view.isLoading, try await view.evaluateJavaScript("""
                    document.readyState === 'complete' && [...document.images].every(i=>i.complete) &&
                    window.innerWidth === \(Int(view.bounds.width)) && window.innerHeight === \(Int(view.bounds.height))
                    """) as? Bool == true { break }
            } while true
            let frame = host.convert(view.bounds, from: view)
            let rect = NSRect(x: frame.minX, y: host.isFlipped ? size.height - frame.maxY : frame.minY,
                              width: frame.width, height: frame.height)
            images.append((try await view.takeSnapshot(configuration: nil), rect))
        }
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let graphics = NSGraphicsContext(bitmapImageRep: rep) else { throw Failure.render }
        host.cacheDisplay(in: host.bounds, to: rep)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        for (image, rect) in images { image.draw(in: rect) }
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.representation(using: .png, properties: [:]) else { throw Failure.render }
        try data.write(to: directory.appending(path: name + ".png"), options: .atomic)
        print("Rendered", name)
    }
}
