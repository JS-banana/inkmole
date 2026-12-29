import AppKit
import WebKit

/// A finite, synthetic run in the preview executable. Output consists of counts,
/// durations and a scenario name. No DOM text, URLs or record IDs are reported.
enum WorkspaceMeasure {
    enum Failure: Error {
        case invalidArguments, wrongSource, timeout, layout
        case changedRows(Int), unexpectedPages(Int), unexpectedScope(Int)
        case wrongDocument, invalidated, loadingFailure, unexpectedPolls(Int)
    }
    enum Scenario: String { case single, resident, pair, lookup }

    private static func elapsed(_ since: ContinuousClock.Instant) -> Double {
        let c = since.duration(to: .now).components
        return Double(c.seconds) * 1_000 + Double(c.attoseconds) / 1e15
    }

    private static func percentile(_ values: [Double], _ fraction: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.sorted()[Int(ceil(Double(values.count) * fraction)) - 1]
    }

    private static func report(_ fields: [String: Double]) throws {
        var data = try JSONEncoder().encode(fields)
        data.append(10)
        try FileHandle.standardOutput.write(contentsOf: data)
    }

    private static func ready(_ site: Site, in window: WorkspaceWindow, model: Workbench,
                              width: Int, height: Int, writeProbe: Bool = true) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        guard let tab = model.browsers[site], tab.isSample, !tab.view.configuration.websiteDataStore.isPersistent
        else { throw Failure.wrongSource }
        let web = tab.view
        while .now < deadline {
            window.contentView?.layoutSubtreeIfNeeded()
            if web.window === window, !web.isHidden, web.bounds.width == CGFloat(width), web.bounds.height == CGFloat(height),
               !web.isLoading, web.url?.absoluteString == "about:blank", tab.isAvailable {
                let response = try await web.callAsyncJavaScript("""
                    const input = document.querySelector('[data-composer]');
                    if (document.readyState !== 'complete' || !input || input.disabled || !input.getClientRects().length ||
                        innerWidth !== width || innerHeight !== height) return false;
                    if (!window.probedInput) window.probedInput = input;
                    if (window.probedInput !== input) return false;
                    if (writeProbe) {
                        // Test DOM write/readback without asking the OS to focus or
                        // activate a text service while a measurement is in progress.
                        const field = input.isContentEditable ? 'textContent' : 'value';
                        const before = input[field];
                        input[field] += '样';
                        const writable = input[field] === before + '样';
                        input[field] = before;
                        return writable;
                    }
                    return true;
                    """, arguments: ["width": width, "height": height, "writeProbe": writeProbe], in: nil, contentWorld: .page)
                if response as? Bool == true { return }
            }
            try await Task.sleep(for: .milliseconds(2))
        }
        throw Failure.timeout
    }

    /// Host and web content are measured separately. A native bitmap does not
    /// include the remote layers and a WebKit snapshot is not a display timestamp.
    private static func draw(_ window: WorkspaceWindow, model: Workbench) async throws -> (Double, Double) {
        guard let host = window.contentView else { throw Failure.layout }
        let size = host.bounds.size
        let t = ContinuousClock.now
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw Failure.layout }
        rep.size = size
        host.layoutSubtreeIfNeeded()
        host.cacheDisplay(in: host.bounds, to: rep)
        let native = elapsed(t)
        let w = ContinuousClock.now
        for site in model.displayedSites(width: size.width) {
            guard let tab = model.browsers[site], tab.isSample, !tab.view.isHidden,
                  tab.view.url?.absoluteString == "about:blank" else { throw Failure.wrongSource }
            let image = try await tab.view.takeSnapshot(configuration: nil)
            guard image.isValid else { throw Failure.layout }
        }
        return (native, elapsed(w))
    }

    /// After measuring idle cost, exercise the first new submission on every
    /// sample page. In the resident scenario start on a formerly hidden site.
    private static func afterIdle(_ window: WorkspaceWindow, model: Workbench, scenario: Scenario) async throws -> Double {
        if model.lookingUp { model.escapeLookup(composing: false) }
        var worst = 0.0
        var expected = model.history.rows.count
        var full: [TurnReference] = []
        for site in [Site.claude, .chatGPT, .deepSeek] {
            guard let tab = model.browsers[site] else { continue }
            if scenario == .resident { model.switchWebsite(site, width: 1190) }
            let width = scenario == .pair ? (site == .chatGPT ? 594 : 595) : 1190
            try await ready(site, in: window, model: model, width: width,
                            height: scenario == .pair ? 694 : 732, writeProbe: false)
            guard let sample = tab.sample, !tab.view.configuration.websiteDataStore.isPersistent,
                  sample.allows(tab.view, fixture: sample.context.conversation.remote),
                  tab.view.url?.absoluteString == "about:blank" else { throw Failure.wrongSource }
            let text = "闲置后的书店演练 · " + site.rawValue
            let time = ContinuousClock.now
            let sent = try await tab.view.callAsyncJavaScript("""
                if (location.href !== 'about:blank') return false;
                const box = document.querySelector('[data-composer]');
                const action = document.querySelector('#send[data-testid=send-button]');
                if (!box || !action) return false;
                if (box.isContentEditable) box.textContent = text; else box.value = text;
                action.click();
                return true;
                """, arguments: ["text": text], in: nil, contentWorld: .page)
            guard sent as? Bool == true else { throw Failure.wrongDocument }
            if tab.scope == .off {
                let armed = try await tab.view.callAsyncJavaScript("return !!globalThis.__amberKeeperLive",
                    arguments: [:], in: nil, contentWorld: .defaultClient)
                guard armed as? Bool == false else { throw Failure.unexpectedScope(1) }
                continue
            }
            expected += 1
            while model.history.rows.count < expected, elapsed(time) < 5_000 {
                try await Task.sleep(for: .milliseconds(5))
            }
            guard let row = model.history.rows.first, model.history.rows.count == expected,
                  row.prompt == text, row.key == sample.context.conversation else { throw Failure.changedRows(model.history.rows.count) }
            worst = max(worst, elapsed(time))
            if tab.scope == .full { full.append(row.reference) }
            else if row.answer != nil || row.state != "question" { throw Failure.invalidated }
        }
        let end = ContinuousClock.now + .seconds(7)
        while full.contains(where: { model.history.turn($0)?.state != "complete" }) && .now < end {
            try await Task.sleep(for: .milliseconds(40))
        }
        guard full.allSatisfy({ model.history.turn($0)?.state == "complete" }),
              model.history.rows.count == expected else { throw Failure.changedRows(model.history.rows.count) }
        return worst
    }

    static func run(_ window: WorkspaceWindow, model: Workbench) async throws {
        let args = CommandLine.arguments
        guard model.mode == .preview, model.browsers.isEmpty, Bundle.main.bundleIdentifier == "com.amberkeeper.macos.preview",
              let i = args.firstIndex(of: "--measure-workspace"), args.indices.contains(i + 2),
              let scenario = Scenario(rawValue: args[i + 1]), let seconds = Int(args[i + 2]), (2...3600).contains(seconds)
        else { throw Failure.invalidArguments }
        let off = args.contains("--browse-only")
        if off {
            for rule in model.recording.all { rule.confirm(.off, editing: rule.edit) }
        }
        let start = ContinuousClock.now
        model.visit(.chatGPT)
        try await ready(.chatGPT, in: window, model: model, width: 1190, height: 732)
        try report(["first": elapsed(start)])
        var switches: [Double] = []
        var queries: [Double] = []
        switch scenario {
        case .single: break
        case .resident:
            for site in [Site.claude, .deepSeek, .chatGPT] {
                model.switchWebsite(site, width: 1190)
                try await ready(site, in: window, model: model, width: 1190, height: 732)
            }
        case .pair:
            model.beginPair(with: .claude)
            try await ready(.chatGPT, in: window, model: model, width: 594, height: 694)
            try await ready(.claude, in: window, model: model, width: 595, height: 694)
        case .lookup:
            model.search()
            model.query = "周六"
            guard let hit = model.hits.first(where: { $0.thread.id.remote == "weekend" }) else { throw Failure.layout }
            model.readHit(hit.id)
            try await ready(.chatGPT, in: window, model: model, width: 870, height: 732, writeProbe: false)
        }
        let assembled = elapsed(start)
        if scenario == .resident {
            for i in 1...30 {
                let site = Site.allCases[i % 3]
                let time = ContinuousClock.now
                model.switchWebsite(site, width: 1190)
                try await ready(site, in: window, model: model, width: 1190, height: 732)
                switches.append(elapsed(time))
            }
        }
        if scenario == .lookup {
            model.backToHits()
            for i in 0..<30 {
                let time = ContinuousClock.now
                model.query = i.isMultiple(of: 2) ? "潮汐" : "周六"
                guard model.hits.count == (i.isMultiple(of: 2) ? 1 : 5) else { throw Failure.layout }
                queries.append(elapsed(time))
                await Task.yield()
            }
            guard let match = model.hits.first(where: { $0.thread.id.remote == "weekend" }) else { throw Failure.layout }
            model.readHit(match.id)
        }
        try await Task.sleep(for: .milliseconds(180))
        var host: [Double] = [], web: [Double] = []
        for _ in 0..<5 {
            let times = try await draw(window, model: model)
            host.append(times.0)
            web.append(times.1)
        }
        // Exclude startup draw and temporary snapshot allocations from idle time.
        try await Task.sleep(for: .seconds(3))
        let tabs = Array(model.browsers.values)
        let expected = scenario == .resident ? 3 : scenario == .pair ? 2 : 1
        let live = tabs.filter { $0.scope != .off }.count
        let expectedLive = off ? 0 : min(expected, 2)
        func checkState() throws {
            guard model.history.rows.count == 14 else { throw Failure.changedRows(model.history.rows.count) }
            guard tabs.count == expected else { throw Failure.unexpectedPages(tabs.count) }
            guard tabs.allSatisfy({ $0.view.url?.absoluteString == "about:blank" }) else { throw Failure.wrongDocument }
            guard tabs.allSatisfy(\.isAvailable) else { throw Failure.invalidated }
            guard tabs.allSatisfy({ $0.issue == nil }) else { throw Failure.loadingFailure }
            let active = tabs.filter { $0.scope != .off }.count
            guard active == expectedLive else { throw Failure.unexpectedScope(active) }
        }
        try checkState()
        let before = tabs.reduce(0) { $0 + $1.samplePollCount }
        try report(["setup": assembled, "pages": Double(tabs.count), "live": Double(live),
                    "switch50": percentile(switches, 0.5), "switch95": percentile(switches, 0.95),
                    "query95": percentile(queries, 0.95), "bitmap50": percentile(host, 0.5), "web50": percentile(web, 0.5)])
        let idle = ContinuousClock.now
        try await Task.sleep(for: .seconds(seconds + 1))
        let polls = tabs.reduce(0) { $0 + $1.samplePollCount } - before
        try checkState()
        guard off ? polls == 0 : polls > 0 else { throw Failure.unexpectedPolls(polls) }
        let rate = Double(polls) * 1_000 / elapsed(idle)
        let recovery = try await afterIdle(window, model: model, scenario: scenario)
        try report(["pollHz": rate, "resumeCapture": recovery])
    }
}
