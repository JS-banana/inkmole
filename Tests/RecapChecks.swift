import AppKit

func checkRecap() throws {
    let model = try Bookshop.make()
    defer { model.close() }
    let recap = model.recap
    let entries = model.recapEntries
    try require(recap.available && entries.count == 4 && Set(entries.map(\.site)).count == 3 &&
                entries.map(\.day?.month) == [11,12,12,12] && entries[1].number == 3 &&
                entries[2].state == .partial && entries[2].answer != nil,
                "U04 sample references resolve visible original turns in known chronological order")
    let hits = model.history.hits("试营业", site: nil, savedOnly: false, scope: .all)
    try require(hits.first?.excerpt(displaying: "周末开店的准备清单")?.contains("试营业") == true,
                "A shorter sample title never hides the only matching words in a prompt")
    let initial = model.history.rows
    let note = recap.note
    guard let missing = initial.first(where: { $0.state == "question" }) else { throw WorkspaceFailure.missingTab }
    model.toggleRecap(missing)
    try require(model.recapEntries.contains(where: { $0.id == missing.reference && $0.state == .question && $0.answer == nil }),
                "U04 a question-only reference never manufactures a missing reply")
    recap.mineOnly = true
    try require(model.recapEntries.allSatisfy { $0.answer == nil && $0.state == nil } && model.history.rows == initial &&
                recap.note == note, "U04 only-my-words removes replies and their status from presentation, never the record")
    recap.mineOnly = false
    model.showRecap()
    model.followReference(entries[1].id)
    try require(model.page == .history && model.selected == entries[1].id && model.returnedTurn == entries[1].id &&
                model.recapReturn == entries[1].id && model.browsers.isEmpty,
                "U04 an origin link targets the precise local turn without opening a website")
    model.showRecap()
    try require(model.page == .recap && model.recapAnchor == entries[1].id,
                "U04 returning from the original text retains the recap position")
    let edit = recap.edit
    let personal = "  后记原话\n\n    e\u{301} 与 🐈  "
    try require(recap.confirm(personal, editing: edit) && !recap.confirm("晚到编辑", editing: edit) &&
                recap.note.utf8.elementsEqual(personal.utf8), "U04 a note preserves exact bytes and rejects late edits")
    let original = initial.first { $0.reference == entries[1].id }!
    model.toggleRecap(original)
    try require(model.history.rows == initial && !model.recapEntries.contains(where: { $0.id == original.reference }) &&
                recap.note == personal && model.history.hits("后记原话", site: nil, savedOnly: false, scope: .all).isEmpty,
                "U04 removing a reference changes neither source text nor note, and notes do not enter conversation search")
    model.toggleRecap(original)
    model.toggleComparison(original)
    model.unmark(original)
    let updated = model.history.turn(original.reference)!
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    try require(updated.state == "complete" && model.comparison.turns(in: model.history) == [updated] &&
                model.copy(.answer, of: updated, to: pasteboard) && pasteboard.string(forType: .string) == updated.answer &&
                model.recapEntries.first(where: { $0.id == updated.reference })?.answer == updated.answer,
                "U04 copy, comparison, unmark and recap resolve the same retained text")
    let unlinked = Workbench(mode: .preview, sample: [LocalTurn(id: "1", site: "Claude", conversation: "same",
                                                               prompt: "未关联", answer: nil, state: "question")])
    defer { unlinked.close() }
    unlinked.toggleRecap(unlinked.history.rows[0])
    unlinked.showRecap()
    try require(!unlinked.recap.available && unlinked.recapEntries.isEmpty && unlinked.page == .history,
                "No implicit review ownership or note storage for unlinked data")
}

func checkRecapIsolation() throws {
    let f = AccountSample()
    let library = try f.library()
    let model = Workbench(isolated: library)
    defer { model.close() }
    let first = f.rows[0], repeated = f.rows[2], other = f.rows[4]
    let hidden = f.rows[1]
    model.toggleRecap(hidden)
    try require(model.recapEntries.isEmpty, "U04 a matching local ID from a hidden profile is not a review entry")
    model.toggleRecap(first)
    model.toggleRecap(repeated)
    model.toggleRecap(other)
    let book = model.recap
    try require(model.recapEntries.map(\.id) == [first.reference, repeated.reference, other.reference] &&
                model.recapEntries.allSatisfy { $0.day == nil } && model.recapEntries.map(\.number) == [2, 1, 1],
                "U04 repeated submissions retain their own positions and unknown times stay unknown")
    _ = book.confirm("档案甲独立后记", editing: book.edit)
    let pending = book.edit
    model.showRecap()
    model.editNote = pending
    try library.select(f.b.key)
    model.toggleRecap(first)
    model.followReference(first.reference)
    try require(model.recapEntries.map(\.id) == [other.reference] && model.selected == nil &&
                model.editNote == nil && book.note.isEmpty && !book.confirm("不应串档", editing: pending),
                "U04 switching profiles withdraws inaccessible references and editors, keeping the visible site's references")
    model.toggleRecap(hidden)
    _ = book.confirm("乙的后记", editing: book.edit)
    try library.select(f.a.key)
    try require(model.recapEntries.count == 3 && book.note == "档案甲独立后记" &&
                !model.recapEntries.contains(where: { $0.id == hidden.reference }),
                "U04 same IDs after a profile round trip cannot substitute a different original or note")
    let oldEdit = book.edit
    library.lock()
    try require(!book.available && model.recapEntries.isEmpty && book.note.isEmpty && !book.confirm("失效", editing: oldEdit),
                "I04 locking withdraws review text, note and old editor permission")
    try library.unlock(f.work, selecting: [f.other.key])
    try require(model.recapEntries.isEmpty && book.note.isEmpty, "I04 another space never inherits a review")
}
