import Foundation

func checkReversibleRecords() throws {
    let f = AccountSample()
    let library = try f.library()
    let model = Workbench(isolated: library)
    defer { model.close() }
    let before = model.history.rows
    let a = f.rows[2], c = f.rows[4], hidden = f.rows[1]
    model.toggleRecap(a)
    model.toggleRecap(c)
    _ = model.recap.confirm("独立后记", editing: model.recap.edit)
    model.toggleComparison(a)
    model.toggleComparison(c)
    model.chooseSample(a)
    model.toggleComparison(a)
    try require(model.history.rows == before && model.comparison.ids == [c.reference] &&
                model.comparison.chosen == nil, "L07 removing a chosen column changes no local record and picks no substitute")
    model.unmark(a)
    let plain = model.history.turn(a.reference)!
    try require(plain.state == "complete" && plain.answer == a.answer && model.trashItems.isEmpty,
                "L01 removing a bookmark leaves a complete retained answer")
    model.toggleComparison(plain)
    model.chooseSample(plain)
    model.query = "甲第一次"
    try require(model.hits.count == 1 && model.comparison.chosen == a.reference, "L07 only an explicitly selected answer is chosen")
    try require(library.requestRemoval(.conversation(hidden.key)) == nil &&
                library.requestRemoval(.answer(hidden.reference)) == nil, "Hidden owners cannot issue removal requests")
    guard let single = library.requestRemoval(.answer(plain.reference)) else { throw WorkspaceFailure.missingTab }
    try library.moveToTrash(single)
    let stripped = model.history.turn(a.reference)
    try require(stripped?.prompt.utf8.elementsEqual(a.prompt.utf8) == true && stripped?.answer == nil &&
                stripped?.state == "removed" && model.hits.isEmpty && !model.history.contains(plain) &&
                (try? library.mark(plain, kept: true)) == nil,
                "L01 only the exact retained answer disappears, including from search and stale bookmark actions")
    try require(model.comparison.ids == [c.reference] && model.comparison.chosen == nil &&
                model.comparison.choiceRemoved && model.recapEntries.first?.state == .removed &&
                model.recapEntries.first?.answer == nil && model.recap.note == "独立后记",
                "L07 deleting the answer withdraws its comparison and selected state, preserving other choices and the note")
    let export = try library.preview(.init(target: .visible, role: .both))
    try require(export?.text.contains("甲第一次") == false && export?.text.contains("回答已移除") == true &&
                export?.text.contains("独立后记") == false,
                "U04 exported message roles no longer contain the independently removed answer or its note")
    let firstItem = model.trashItems[0]
    guard let whole = library.requestRemoval(.conversation(a.key)) else { throw WorkspaceFailure.missingTab }
    try library.moveToTrash(whole)
    try require(model.history.rows == [c] && model.recapEntries.map(\.id) == [c.reference] &&
                model.trashItems.count == 1 && model.trashItems[0].target == .conversation(a.key) &&
                (try? library.restore(firstItem)) == nil && model.recap.note == "独立后记",
                "U04 a trashed thread withdraws every reference, never the later independent note")
    let archived = model.trashItems[0]
    try library.restore(archived)
    try require(model.history.rows.map(\.reference) == before.map(\.reference) &&
                model.history.turn(a.reference)?.state == "removed" && model.recapEntries.first?.answer == nil &&
                model.hits.isEmpty && model.trashItems.count == 1 && (try? library.restore(archived)) == nil,
                "L02 thread restoration preserves insertion order and does not independently restore an earlier removed answer")
    try library.restore(model.trashItems[0])
    try require(model.history.turn(a.reference) == plain && model.recapEntries.first?.answer == a.answer &&
                model.hits.count == 1 && model.comparison.chosen == nil && model.trashItems.isEmpty,
                "L02 restoring only the answer brings back its original content, never canceled selection or bookmark")
    guard let pending = library.requestRemoval(.conversation(a.key)) else { throw WorkspaceFailure.missingTab }
    try library.select(f.b.key)
    try require((try? library.moveToTrash(pending)) == nil && model.trashItems.isEmpty &&
                model.history.turn(hidden.reference) == hidden, "U04 a pending A removal cannot be confirmed against B")
    library.lock()
    try require(model.trashItems.isEmpty && (try? library.restore(archived)) == nil,
                "I04 a locked library exposes no bin entries or restoration actions")
}

func checkTrashDuringCapture() async throws {
    let model = try Bookshop.make()
    defer { model.close() }
    let a = try await opened(.chatGPT, in: model)
    let c = try await opened(.claude, in: model)
    try await awaitSample { try await hasListener(a) }
    guard let original = a.sample else { throw WorkspaceFailure.missingTab }
    let library = original.library
    let key = original.context.conversation
    let oldID = library.localSession(key)
    let ticket = try library.submit("对应的新一轮", eventID: UUID(), on: original.context)
    try library.receive("已写入片段", complete: false, revision: 1, for: ticket)
    guard let move = library.requestRemoval(.conversation(key)) else { throw WorkspaceFailure.missingTab }
    model.toggleComparison(model.history.turn(ticket.turn)!)
    model.query = "已写入片段"
    model.requestRemoval = move
    model.confirmRemoval(move)
    try await awaitSample { try await !hasListener(a) }
    try require(model.history.thread(key) == nil && model.hits.isEmpty && model.comparison.ids.isEmpty &&
                model.heading(for: key) == nil && model.recording[.chatGPT].block == .trash &&
                a.selection == nil && a.scope == .off && c.scope == .questions,
                "L06 moving a live thread stops only its own observer and removes local titles, results and comparisons")
    guard let browsing = a.sample else { throw WorkspaceFailure.missingTab }
    try require(!library.isCurrent(original.context) && library.isCurrent(browsing.context) &&
                library.destination(key, on: browsing.context) == nil &&
                (try? library.authorize(.full, on: browsing.context)) == nil &&
                (try? library.receive("迟到的完成回执", complete: true, revision: 2, for: ticket)) == nil,
                "L06 reopening a hidden conversation is browse-only and cannot admit old callbacks")
    try await sampleSubmit("仅网页，不补录", to: a)
    let item = model.trashItems[0]
    model.restore(item)
    let rule = model.recording[.chatGPT]
    try require(library.localSession(key) == oldID && oldID != nil && a.scope == .off &&
                model.history.turn(ticket.turn)?.answer == "已写入片段" && model.history.rows.count == 15,
                "L06 restoration returns the same session and partial bytes, never the intervening submission or grant")
    try require(rule.confirm(.full, editing: rule.edit), "L06 the same page requires a fresh authorization after restore")
    try await awaitSample { try await hasListener(a) }
    try await awaitSample { try await a.view.evaluateJavaScript("!!document.querySelector('[data-testid=send-button]')") as? Bool == true }
    try await sampleSubmit("恢复后才发送", to: a)
    try await awaitSample { model.history.rows.first?.state == "complete" }
    try require(model.history.rows.first?.prompt == "恢复后才发送" && model.history.rows.count == 16 &&
                !model.history.rows.contains(where: { $0.prompt == "仅网页，不补录" }),
                "L06 only newly posted messages enter the restored session")
}

func checkClearedSample() throws {
    let f = AccountSample()
    let library = try f.library()
    let link = Site.chatGPT.conversationURL("shared")!
    let key = f.rows[0].key
    let oldID = library.localSession(key)
    let page = try library.attach(f.a.key, environment: f.a.dataStoreID, at: link, evidence: f.a.principal)
    let old = try library.authorize(.full, on: page)
    let oldTurn = try library.submit("再试一次", eventID: UUID(), on: old)
    let request = library.requestRemoval(.conversation(key))!
    try library.moveToTrash(request)
    let fresh = try library.afterClearingSampleTrash()
    try require(fresh.localSession(key) == nil && fresh.history.thread(key) == nil &&
                (try? fresh.receive("迟到", complete: true, revision: 1, for: oldTurn)) == nil,
                "L06 a discarded synthetic session cannot be resurrected by a receipt")
    let newPage = try fresh.attach(f.a.key, environment: f.a.dataStoreID, at: link, evidence: f.a.principal)
    let live = try fresh.authorize(.full, on: newPage)
    let submission = try fresh.submit("再试一次", eventID: UUID(), on: live)
    try require(fresh.localSession(key) != nil && oldID != fresh.localSession(key) &&
                submission.turn != oldTurn.turn && fresh.history.thread(key)?.turns.count == 1 &&
                fresh.history.thread(key)?.turns[0].answer == nil && fresh.history.turn(f.rows[4].reference) == f.rows[4],
                "L06 after a clear only a new submission creates fresh local session and turn IDs, preserving other owners")
}
