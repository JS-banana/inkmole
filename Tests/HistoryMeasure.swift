import SQLite3
import SwiftUI

// Synthetic inputs only. Use the development schema in a private temporary directory.
private enum MeasureFailure: Error { case fixture, open, prepare, insert, unexpectedCount, render }

private func milliseconds(_ start: ContinuousClock.Instant, _ end: ContinuousClock.Instant = .now) -> Double {
    let duration = start.duration(to: end).components
    return Double(duration.seconds) * 1000 + Double(duration.attoseconds) / 1e15
}

private func quantile(_ samples: [Double], _ percentile: Double) -> String {
    let index = Int(ceil(Double(samples.count) * percentile)) - 1
    return String(format: "%.2f", samples.sorted()[max(0, index)])
}

private func seed(_ file: URL, count: Int) throws {
    _ = try RecordStore.create(at: file)
    guard let path = realpath(file.path, nil) else { throw MeasureFailure.open }
    defer { free(path) }
    var db: OpaquePointer?
    guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK,
          let db else { sqlite3_close(db); throw MeasureFailure.open }
    defer { sqlite3_close(db) }
    let body = String(repeating: "桥下有一家书店。雨过天晴，我们沿着河岸散步。A quiet afternoon on the canal.\n", count: 5)
    let sql = """
        WITH RECURSIVE samples(n) AS (VALUES(0) UNION ALL SELECT n+1 FROM samples WHERE n+1 < ?1)
        INSERT INTO turns(id, site, conversation, prompt, answer, state)
        SELECT printf('00000000-0000-4000-8000-%012d', n),
            CASE (n / 8) % 3 WHEN 0 THEN 'ChatGPT' WHEN 1 THEN 'Claude' ELSE 'DeepSeek' END,
            CAST(n / 8 AS TEXT), CAST((CASE WHEN n % 100 = 0 THEN '木棉' ELSE '沿河' END) || '的照片第 ' || n || ' 张' AS BLOB),
            CAST(?2 || n AS BLOB), 'complete' FROM samples
        """
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw MeasureFailure.prepare }
    defer { sqlite3_finalize(statement) }
    let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    guard sqlite3_bind_int64(statement, 1, Int64(count)) == SQLITE_OK,
          sqlite3_bind_text(statement, 2, body, -1, copy) == SQLITE_OK,
          sqlite3_step(statement) == SQLITE_DONE, sqlite3_changes(db) == count else { throw MeasureFailure.insert }
}

// The model is populated before timing the first offscreen layout and bitmap, independently of SQL.
private func firstDraw(_ model: Workbench) throws -> Double {
    let start = ContinuousClock.now
    let view = WorkbenchView(model: model).frame(width: 1180, height: 760).environment(\.colorScheme, .light)
    let host = NSHostingView(rootView: view)
    host.frame = NSRect(x: 0, y: 0, width: 1180, height: 760)
    host.appearance = NSAppearance(named: .aqua)
    host.layoutSubtreeIfNeeded()
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1180, pixelsHigh: 760,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw MeasureFailure.render }
    rep.size = host.frame.size
    host.cacheDisplay(in: host.bounds, to: rep)
    return milliseconds(start)
}

@concurrent private func timedSearch(_ history: History) async -> (ContinuousClock.Instant, ContinuousClock.Instant, Int) {
    let start = ContinuousClock.now
    let matches = await history.search("木棉", site: nil, savedOnly: false, scope: .all)
    return (start, .now, matches.count)
}

private func measureWrites(_ store: RecordStore, _ history: History) async throws {
    func write() throws -> (ContinuousClock.Instant, ContinuousClock.Instant) {
        let row = LocalTurn(id: UUID().uuidString, site: "Claude", conversation: "write",
                            prompt: "独立写入样本", answer: nil, state: "question")
        let start = ContinuousClock.now
        try store.save(row)
        return (start, .now)
    }
    var idle: [Double] = [], concurrent: [Double] = [], searches: [Double] = []
    var overlaps = 0
    for _ in 0..<20 {
        let (idleStart, idleEnd) = try write()
        idle.append(milliseconds(idleStart, idleEnd))
        async let lookup = timedSearch(history)
        try await Task.sleep(for: .milliseconds(10))
        let (start, end) = try write()
        let (queryStart, queryEnd, count) = await lookup
        guard count == history.rows.count / 100 else { throw MeasureFailure.unexpectedCount }
        if queryStart < start && end < queryEnd { overlaps += 1 }
        concurrent.append(milliseconds(start, end))
        searches.append(milliseconds(queryStart, queryEnd))
    }
    guard try store.list(in: ("Claude", "write")).count == 40 else { throw MeasureFailure.unexpectedCount }
    print("WRITE p95 ms idle", quantile(idle, 0.95), "during query", quantile(concurrent, 0.95),
          "query p95", quantile(searches, 0.95), "confirmed overlaps", overlaps, "/20")
}

func measureLongThreads() throws {
    for count in [32, 256, 512] {
        let rows = LongThread.rows(count: count)
        let model = Workbench(mode: .preview, sample: rows)
        defer { model.close() }
        let draws = try (0..<3).map { _ in try autoreleasepool { try firstDraw(model) } }
        model.focus(rows[0])
        guard model.history.position(of: rows[0]) == count, model.returnedTurn == rows[0].reference else {
            throw MeasureFailure.unexpectedCount
        }
        let focused = try firstDraw(model)
        print("THREAD", count, "bitmap ms p50 of 3", quantile(draws, 0.5), "last requested", quantile([focused], 1))
    }
}

/// Keep UI availability, first *complete* projection and a no-change return separate.
private func measureFeed(_ store: RecordStore, count: Int) async throws {
    let source = HistoryFeed(store: store)
    defer { source.close() }
    var ready: History?
    var publications = 0
    source.onUpdate = { update in
        if case let .ready(history) = update { ready = history; publications += 1 }
    }
    let start = ContinuousClock.now
    try source.refresh()
    let first = milliseconds(start)
    let deadline = start + .seconds(10)
    var largestGap = first
    var prior = ContinuousClock.now
    while ready == nil && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
        let now = ContinuousClock.now
        largestGap = max(largestGap, milliseconds(prior, now))
        prior = now
    }
    let total = milliseconds(start)
    guard ready?.rows.count == count else { throw MeasureFailure.unexpectedCount }
    var warm: [Double] = []
    for _ in 0..<30 {
        let start = ContinuousClock.now
        try source.refresh()
        warm.append(milliseconds(start))
    }
    guard publications == 1 else { throw MeasureFailure.unexpectedCount }
    print("FEED", count, "ms first call", quantile([first], 1), "complete", quantile([total], 1),
          "max observed 1ms interval", quantile([largestGap], 1), "warm p95", quantile(warm, 0.95))
}

func measureHistory() async throws {
    for count in [1_000, 10_000, 100_000] {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let file = directory.appending(path: "Records.sqlite")
        defer { try? FileManager.default.removeItem(at: directory) }
        try seed(file, count: count)

        let loadStart = ContinuousClock.now
        let store = try RecordStore(url: file)
        let rows = try store.list()
        let load = milliseconds(loadStart)
        let projectStart = ContinuousClock.now
        let model = Workbench(mode: .preview, sample: rows)
        let project = milliseconds(projectStart)
        let history = model.history
        guard rows.count == count, history.threads.count == count / 8,
              model.hits.count == history.threads.count else { throw MeasureFailure.unexpectedCount }
        let renders = try (0..<3).map { _ in try autoreleasepool { try firstDraw(model) } }
        model.close()

        let pageStart = ContinuousClock.now
        var page = try store.page(limit: 256)
        let firstPage = milliseconds(pageStart)
        var offset = 0
        var pages = 0
        var fetch = firstPage
        while true {
            pages += 1
            guard page.rows.elementsEqual(rows.dropFirst(offset).prefix(page.rows.count)) else { throw MeasureFailure.fixture }
            offset += page.rows.count
            guard let cursor = page.next else { break }
            let start = ContinuousClock.now
            page = try store.page(before: cursor, limit: 256)
            fetch += milliseconds(start)
        }
        guard offset == count else { throw MeasureFailure.unexpectedCount }
        print("MEASURE", count, "rows", history.threads.count, "threads. ms SQL", quantile([load], 1),
              "projection", quantile([project], 1), "bitmap p50 of 3", quantile(renders, 0.5),
              "first 256", quantile([firstPage], 1), "all pages", pages, quantile([fetch], 1))
        let queries = [("木棉", count / 100), ("unavailable", 0), ("书店", count)]
        var samples = Array(repeating: [Double](), count: queries.count)
        for _ in 0..<20 {
            for (index, item) in queries.enumerated() {
                let start = ContinuousClock.now
                let hits = await history.search(item.0, site: nil, savedOnly: false, scope: .all)
                samples[index].append(milliseconds(start))
                guard hits.count == item.1 else { throw MeasureFailure.unexpectedCount }
            }
        }
        for (index, sample) in samples.enumerated() {
            print("QUERY", count, "hits", queries[index].1, "ms p50", quantile(sample, 0.5), "p95", quantile(sample, 0.95))
        }
        try await measureFeed(store, count: count)
        if count == 100_000 { try await measureWrites(store, history) }
    }
    try measureLongThreads()
}
