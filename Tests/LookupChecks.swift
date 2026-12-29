import AppKit
import WebKit

func checkLookup() async throws {
    let model = try Bookshop.make()
    defer { model.close() }
    let tab = try await opened(.chatGPT, in: model)
    let generation = tab.sample?.context
    let original = tab.view
    _ = try await original.evaluateJavaScript("""
        window.beforeLookup = document.querySelector('[data-composer]');
        beforeLookup.value = '写到一半，留个位置';
        beforeLookup.setSelectionRange(1,5);
        window.beforeMain = document.querySelector('main');
        beforeMain.scrollTop = 24;
        window.beforeY = beforeMain.scrollTop;
        true
        """)
    model.search()
    model.query = "周六"
    model.source = .claude
    model.scope = .prompt
    guard let hit = model.hits.first(where: { $0.turn.conversation == "weekend" }) else { throw WorkspaceFailure.missingTab }
    model.readHit(hit.id)
    try require(model.lookingUp && model.page == .web && model.lookupTurn == hit.id &&
                model.history.position(of: hit.turn) == 2 && model.browsers.count == 1 && model.currentTab === tab &&
                model.hits.allSatisfy { $0.turn.site == "Claude" && $0.turn.prompt.contains("周六") },
                "U03 local search opens Claude's second turn without navigating or creating Claude")
    let previous = model.selected
    model.backToHits()
    try require(model.lookupTurn == nil && model.selected == previous && model.query == "周六" && model.source == .claude,
                "U03 returning to results retains filters and the exact row")
    model.stepMatch(1)
    try require(model.selected != previous, "U03 next match works while the website is visible")
    model.source = .chatGPT
    model.query = "潮汐"
    model.scope = .answer
    guard let same = model.hits.first else { throw WorkspaceFailure.missingTab }
    model.readHit(same.id)
    try require(same.turn.conversation == "name" && tab.sample?.context == generation && tab.view === original &&
                model.redirect == nil && model.currentSite == .chatGPT,
                "U03 same-site lookup never loads the other conversation or starts a comparison")
    try require(!model.escapeLookup(composing: true) && model.lookingUp && model.escapeLookup(composing: false) && !model.lookingUp,
                "U03 Escape leaves marked input alone, then dismisses the reference")
    let intact = try await original.evaluateJavaScript("""
        beforeLookup === document.querySelector('[data-composer]') && beforeLookup.value === '写到一半，留个位置' &&
        beforeLookup.selectionStart === 1 && beforeLookup.selectionEnd === 5 && beforeMain.scrollTop === beforeY
        """)
    try require(intact as? Bool == true && tab.sample?.context == generation && model.history.rows.count == 14 &&
                !model.history.rows.contains(where: { $0.prompt.contains("写到一半") }),
                "U03 DOM, scroll, draft, selection, document and stored rows survive the round trip")
    model.search()
    model.readHit(same.id)
    model.library()
    try require(model.page == .history && !model.lookingUp && model.selected == same.id && model.scope == .answer &&
                model.source == .chatGPT && model.query == "潮汐", "U03 book entry preserves the selected match")
    model.backToChat()
    model.search()
    model.clearFilters()
    model.scope = .answer
    try require(model.hits.allSatisfy { $0.turn.answer != nil } && model.hits.count == 11,
                "A role filter with no query only lists turns with retained text for that role")
    model.scope = .prompt
    try require(model.hits.count == 14 && model.hits.allSatisfy { $0.excerpt == nil },
                "A prompt-only empty query lists original inputs without reply excerpts")
    model.scope = .all
    try require(model.hits.count == 8 && !LookupLayout(width: 800).sideBySide &&
                LookupLayout(width: 1190).websiteWidth == 870 && LookupLayout(width: 800).websiteWidth == 0,
                "A wide lookup uses 320 points, the narrow lookup uses the main area")
    model.readHit(hit.id)
    tab.sample?.library.lock()
    try require(!model.lookingUp && model.lookupTurn == nil && model.selected == nil && model.hits.isEmpty &&
                model.browsers.isEmpty, "I04 locking invalidates an open reference, its return site and results")
}

func checkHistoryFeed() async throws {
    let files = FileManager.default
    let dir = files.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? files.removeItem(at: dir) }
    let url = dir.appending(path: "Records.sqlite")
    let store = try RecordStore.create(at: url)
    func row(_ text: String) -> LocalTurn {
        LocalTurn(id: UUID().uuidString, site: "Claude", conversation: "example", prompt: text, answer: nil, state: "pending")
    }
    for index in 0..<1100 { try store.save(row("历史 \(index)")) }
    let feed = HistoryFeed(store: store)
    defer { feed.close() }
    var loading = 0, failures = 0, snapshots: [History] = []
    feed.onUpdate = { event in
        switch event {
        case .loading: loading += 1
        case .ready(let snapshot): snapshots.append(snapshot)
        case .unavailable: failures += 1
        }
    }
    try feed.refresh()
    try require(loading == 1 && snapshots.isEmpty, "No incomplete first page is exposed as local history")
    try await awaitSample { snapshots.count == 1 }
    let base = snapshots[0]
    try feed.refresh()
    try feed.refresh()
    try require(base.rows.count == 1100 && base.threads[0].turns.count == 1100 &&
                snapshots.count == 1 && loading == 1, "Unchanged reads revalidate the original file without a full reload")
    let another = row("新提问")
    try store.save(another)
    try store.save(another.updating(answer: "片段", state: "partial"))
    let last = another.updating(answer: "片段和完整文字", state: "complete")
    try store.save(last)
    try await awaitSample { snapshots.last?.rows.first == last }
    try require(snapshots.last?.rows.count == 1101 && snapshots.last?.threads[0].turns.last == last &&
                base.rows.count == 1100 && loading == 1 && failures == 0,
                "Committed fragments coalesce by reference without duplicating a submission or mutating old snapshots")
    let other = try RecordStore(url: url)
    let external = row("另一连接")
    try other.save(external)
    try feed.refresh()
    try await awaitSample { snapshots.last?.rows.first == external }
    let expected = try store.list()
    try require(loading == 2 && snapshots.last?.rows == expected, "External commits invalidate the SQLite snapshot")
    try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    try require((try? feed.refresh()) == nil && failures == 1, "An unchanged database version cannot bypass file permission checks")
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    try feed.refresh()
    try await awaitSample { snapshots.count >= 4 && snapshots.last?.rows.first == external }
    try require(loading == 3, "Safe retry loads the original file after a failed cached read")
    let before = snapshots.count
    try store.save(row("关闭前的迟到写入"))
    feed.close()
    try await Task.sleep(for: .milliseconds(120))
    try require(snapshots.count == before, "A closed library cannot republish a late projection")
}

func checkMarkedInput() throws {
    let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 240, height: 40))
    editor.setMarkedText("zhouliu", selectedRange: NSRange(location: 7, length: 0),
                         replacementRange: NSRange(location: NSNotFound, length: 0))
    try require(WorkspaceWindow.isComposing(editor) && editor.hasMarkedText(),
                "An AppKit preedit is detected before Escape is handled as navigation")
    editor.insertText("周六", replacementRange: editor.markedRange())
    try require(!WorkspaceWindow.isComposing(editor) && editor.string == "周六",
                "Committing Chinese text ends composition without swallowing the input")
}

func checkSnapshotOffsets() throws {
    func row(_ id: String, _ name: String, _ n: Int) -> LocalTurn {
        LocalTurn(id: id, site: name, conversation: "same", prompt: "相同的提问",
                  answer: "不同的回答 \(n)", state: "partial")
    }
    let rows = (0..<49).map { row(String($0), $0.isMultiple(of: 2) ? "Claude" : "ChatGPT", $0) }
    let initial = History(rows)
    let originalHits = initial.hits("回答", site: nil, savedOnly: false, scope: .answer)
    let changed = rows[33].updating(answer: "完全不同的回答", state: "complete")
    let newer = row("new", "ChatGPT", 50)
    let final = newer.updating(answer: "最新的回答", state: "complete")
    let snapshot = initial.applying([changed, newer, final])
    var expected = rows
    expected[33] = changed
    expected.insert(final, at: 0)
    let hits = snapshot.hits("回答", site: nil, savedOnly: false, scope: .answer)
    try require(originalHits.map(\.turn) == rows && snapshot.rows == expected && hits.map(\.turn) == expected &&
                hits.allSatisfy { $0.thread.id == $0.turn.key && snapshot.turn($0.id) == $0.turn },
                "Interleaved rows keep their exact answer and order after an update and an insertion")
    let sample = AccountSample()
    let scoped = try sample.library().history
    try require(scoped.applying([newer]).rows == scoped.rows,
                "An unlinked delta cannot enter an account snapshot")
}
