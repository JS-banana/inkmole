import WebKit

/// One continuous user journey. No fixture reset between browsing, capture,
/// local lookup, two independent replies, reflection, removal and export.
func checkBookshopJourney() async throws {
    let model = try Bookshop.make()
    defer { model.close() }
    let a = try await opened(.chatGPT, in: model)
    try await awaitSample { try await hasListener(a) }
    let initial = model.history.rows.count
    _ = try await a.view.evaluateJavaScript("""
        window.journeyInput = document.querySelector('[data-composer]');
        journeyInput.value = '再短一点，把周六留下。';
        journeyInput.setSelectionRange(6, 8); true
        """)
    model.search()
    model.query = "周六"
    model.source = .claude
    guard let weekend = model.hits.first(where: { $0.thread.id.remote == "weekend" }) else { throw WorkspaceFailure.missingTab }
    model.readHit(weekend.id)
    model.toggleRecap(weekend.turn)
    try require(model.recapEntries.count == 5 && model.history.position(of: weekend.turn) == 2 &&
                model.browsers.count == 1 && model.history.rows.count == initial,
                "Journey: add Claude's second turn to the book while writing on a single ChatGPT page")
    model.escapeLookup(composing: false)
    let editor = try await a.view.evaluateJavaScript("""
        journeyInput === document.querySelector('[data-composer]') && journeyInput.selectionStart === 6 &&
        journeyInput.selectionEnd === 8 && journeyInput.value === '再短一点，把周六留下。'
        """)
    try require(editor as? Bool == true, "Journey: the previous selection still covers the same two Chinese characters")

    model.beginPair(with: .claude)
    guard let c = model.browsers[.claude] else { throw WorkspaceFailure.missingTab }
    let center = model.recording
    try await awaitSample { try await hasListener(c) }
    try await sampleSubmit("给开业明信片留一句邀请", to: a)
    model.interact(with: c)
    try await sampleSubmit("请外婆在周六来剪彩", to: c)
    try await awaitSample { model.history.rows.count == initial + 2 && a.result == .fragment && c.result == .question }
    let original = model.history.rows.first { $0.prompt == "给开业明信片留一句邀请" }!
    center[.claude].pause()
    center.pauseAll()
    let plan = center.resumePlan
    center.resume(plan)
    try await awaitSample { try await hasListener(a) }
    try require(plan.entries.map(\.site) == [.chatGPT] && a.scope == .full && c.scope == .off && center[.claude].paused,
                "Journey: the first partial stays stored and only ChatGPT resumes")
    model.endPair()
    model.showRecap()
    model.recap.mineOnly = true
    let note = "决定只在周六开门，给外婆留下靠窗的位置。"
    try require(model.recapEntries.allSatisfy { $0.answer == nil } &&
                model.recap.confirm(note, editing: model.recap.edit), "Journey: write a separate note while reading only personal messages")
    model.followReference(weekend.id)
    model.keep(weekend.turn)
    guard let saved = model.history.turn(weekend.id) else { throw WorkspaceFailure.missingTab }
    model.toggleComparison(saved)
    model.chooseSample(saved)
    model.beginExport(saved.key)
    guard let first = model.exportRequest else { throw WorkspaceFailure.missingTab }
    let role = ExportChoice(target: .conversation(saved.key), role: .answers, format: .jsonl)
    guard let preview = try model.exportPreview(role, for: first) else { throw WorkspaceFailure.missingTab }
    try require(!preview.text.contains(saved.prompt) && !preview.text.contains(note) && preview.text.contains(saved.answer!),
                "Journey: a retained reply is visible to the answer export without a question, title or note")
    model.exportRequest = nil
    model.askRemoval(.conversation(saved.key))
    guard let request = model.requestRemoval else { throw WorkspaceFailure.missingTab }
    model.confirmRemoval(request)
    try require(model.history.turn(weekend.id) == nil && model.recapEntries.count == 3 &&
                model.comparison.ids.isEmpty && model.comparison.chosen == nil && model.recap.note == note &&
                model.history.turn(original.reference) == original && model.recording[.claude].block == .trash,
                "Journey: removal invalidates the selected reference and comparison without touching the note or other station")
    model.beginExport(nil)
    guard let second = model.exportRequest,
          let exported = try model.exportPreview(.init(target: .visible, role: .both), for: second)
    else { throw WorkspaceFailure.missingTab }
    let checked = try model.verifyExport(exported, for: second)
    try require(checked == exported.text.utf8.count && !exported.text.contains(saved.answer!) &&
                !exported.text.contains(saved.prompt) && !exported.text.contains(note) &&
                (try? model.verifyExport(preview, for: first)) == nil,
                "Journey: file verification excludes the whole hidden thread and invalidates a previous full preview")
    model.exportRequest = nil
    model.restore(model.trashItems[0])
    model.showRecap()
    try require(model.recapEntries.count == 5 && model.recap.mineOnly && model.recap.note == note &&
                model.history.turn(weekend.id) == saved && model.history.rows.count == initial + 2 &&
                model.recording[.claude].effective == .off && a.scope == .full,
                "Journey: restoring the original keeps the note, identity, selection filter and other grant")
    a.sample?.library.lock()
    try require(model.browsers.isEmpty && model.history.rows.isEmpty && model.recapEntries.isEmpty &&
                model.recap.note.isEmpty && model.exportRequest == nil && model.trashItems.isEmpty,
                "Journey: locking releases both pages and all local presentations")
}

func checkSearchStudy() async throws {
    let model = try SearchStudy.make()
    defer { model.close() }
    try require(model.history.threads.count == 60 && model.history.rows.count == 160 &&
                !model.hasWebsites && model.browsers.isEmpty,
                "Study: sixty synthetic conversations are isolated from websites and the development database")
    model.query = "旧木桌"
    try await awaitSample { !model.searching }
    guard let hit = model.hits.first(where: { $0.turn.answer?.contains("来交换") == true }) else {
        throw WorkspaceFailure.missingTab
    }
    try require(model.hits.count == 3 && hit.turn.site == "Claude" &&
                model.history.threads.filter { $0.title == hit.thread.title }.count == 2,
                "Study: retrieval needs both the remembered phrase and the intended context")
    let turns = hit.thread.turns
    try require(turns.count == 3 && turns[1].prompt == turns[2].prompt && turns[1].reference != turns[2].reference &&
                turns[2].answer == "把光留给翻书的人。", "Study: two identical follow-ups resolve to different original answers")
    model.focus(turns[2])
    try require(model.selected == turns[2].reference && model.history.position(of: turns[2]) == 3 &&
                model.browsers.isEmpty, "Study: returning to the original reveals the correct local third turn")
}

/// Long idle work uses the accessory Tests identity, never the interactive preview.
/// The three documents stay attached to a hidden window. No DOM probe runs during
/// the delay, so the first submission also tests a previously hidden listener.
func checkResidence(seconds: Int) async throws {
    let model = try Bookshop.make()
    defer { model.close() }
    let area = NSRect(x: 0, y: 0, width: 1190, height: 732)
    let window = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
    let host = WebsiteView.WebContainer(frame: area)
    window.contentView = host
    defer { window.contentView = nil }
    let a = try await opened(.chatGPT, in: model)
    let c = try await opened(.claude, in: model)
    let d = try await opened(.deepSeek, in: model)
    host.display(model.browsers, visible: [.deepSeek], restoring: false)
    host.layoutSubtreeIfNeeded()
    try await awaitSample { try await hasListener(a) }
    try await awaitSample { try await hasListener(c) }
    let contextA = a.sample?.context
    let contextC = c.sample?.context
    try require(try await !hasListener(d) && host.subviews.count == 3 && a.view.isHidden && c.view.isHidden &&
                !window.isVisible, "Three isolated documents attached, both authorized pages out of sight")
    let initial = model.history.rows
    try FileHandle.standardOutput.write(contentsOf: Data("RESIDENT_READY\n".utf8))
    let start = ContinuousClock.now
    try await Task.sleep(for: .seconds(seconds))
    let elapsed = start.duration(to: .now)
    try require(model.history.rows == initial && contextA == a.sample?.context && contextC == c.sample?.context &&
                a.scope == .full && c.scope == .questions && d.scope == .off, "Idle residency preserves data, grants and document identities")
    for tab in [c, a, d] {
        model.visit(tab.site)
        host.display(model.browsers, visible: [tab.site], restoring: false)
        host.layoutSubtreeIfNeeded()
        try await sampleSubmit("静置后首次提交 " + tab.site.rawValue, to: tab)
    }
    try await awaitSample {
        model.history.rows.count == initial.count + 2 &&
        model.history.rows.contains { $0.prompt == "静置后首次提交 ChatGPT" && $0.state == "complete" }
    }
    let additions = model.history.rows.prefix(2)
    try require(additions.first { $0.prompt == "静置后首次提交 Claude" }?.state == "question" &&
                additions.first { $0.site == "Claude" }?.answer == nil &&
                additions.first { $0.site == "ChatGPT" }?.answer == "周六，来海边翻一页。" &&
                Array(model.history.rows.dropFirst(2)) == initial && model.currentTab === d,
                "First post-idle submissions obey full, questions-only and off, without reordering prior records")
    print("RESIDENT_COMPLETE", elapsed)
}
