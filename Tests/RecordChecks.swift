import Foundation
import SQLite3

func checkRecordStore() throws {
    let files = FileManager.default
    let directory = URL(filePath: files.currentDirectoryPath).appending(path: ".build/\(UUID().uuidString)")
    let url = directory.appending(path: "Records.sqlite")
    defer { try? files.removeItem(at: directory) }

    func expect(_ condition: Bool, _ label: String) throws {
        guard condition else { throw NSError(domain: label, code: 1) }
        print("PASS", label)
    }
    func rejected(_ work: () throws -> Void) -> Bool {
        do { try work(); return false } catch { return true }
    }
    let id = UUID().uuidString
    let prompt = "  e\u{301}\n    中文\0after\t  "
    let answer = "  答复\n\0🦊  "
    let pending = LocalTurn(id: id, site: "ChatGPT", conversation: "a-b_2", prompt: prompt,
                            answer: nil, state: "pending")
    let repeated = LocalTurn(id: UUID().uuidString, site: pending.site, conversation: pending.conversation,
                             prompt: prompt, answer: nil, state: "pending")
    func reply(_ text: String?, _ state: String) -> LocalTurn {
        LocalTurn(id: id, site: pending.site, conversation: pending.conversation,
                  prompt: prompt, answer: text, state: state)
    }
    let partial = reply("  答", "partial")
    let longer = reply("  答复", "partial")
    let final = reply(answer, "complete")
    do {
        let store = try RecordStore.create(at: url)
        try store.save(pending)
        try store.save(repeated)
        try store.save(partial)
        try store.save(longer)
        try expect(rejected { try store.save(partial) } && rejected { try store.save(pending) },
                   "Partial answer cannot shrink or disappear")
        try expect(rejected { try store.save(reply(nil, "complete")) }
                   && rejected { try store.save(reply(answer, "pending")) }
                   && rejected { try store.save(reply(answer, "unknown")) }, "Answer state must match content")
        let invalid = LocalTurn(id: UUID().uuidString, site: pending.site, conversation: "https://example.invalid/c/1",
                                prompt: prompt, answer: nil, state: "pending")
        try expect(rejected { try store.save(invalid) }, "Reject URL in place of conversation ID")
        for (field, site, conversation, text) in [
            ("site", "Claude", pending.conversation, prompt), ("conversation", pending.site, "other", prompt),
            ("prompt bytes", pending.site, pending.conversation, prompt.precomposedStringWithCanonicalMapping)
        ] {
            let changed = LocalTurn(id: id, site: site, conversation: conversation, prompt: text,
                                    answer: answer, state: "complete")
            try expect(rejected { try store.save(changed) }, "Reject conflicting \(field)")
        }
    }
    do {
        let store = try RecordStore(url: url)
        try expect(try store.list() == [repeated, longer], "Reopen preserves order and distinct identical prompts")
        try store.save(final)
        try store.save(final)
        try expect(rejected { try store.save(longer) } && rejected { try store.save(reply(answer + "!", "complete")) },
                   "Completed answer is immutable")
    }
    let saved = try RecordStore(url: url).list()
    try expect(saved == [repeated, final] && saved[1].prompt.utf8.elementsEqual(prompt.utf8)
               && saved[1].answer?.utf8.elementsEqual(answer.utf8) == true, "Reopen preserves UTF-8 and NUL bytes")
    let folderMode = try files.attributesOfItem(atPath: directory.path)[.posixPermissions] as? Int
    let fileMode = try files.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    try expect(folderMode == 0o700 && fileMode == 0o600, "Owner-only records")
    try files.removeItem(at: url)
    try expect(rejected { _ = try RecordStore(url: url) } && !files.fileExists(atPath: url.path),
               "Missing database in existing directory is never recreated")
    let damaged = Data("invalid database".utf8)
    try damaged.write(to: url)
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    try expect(try rejected { _ = try RecordStore(url: url) } && Data(contentsOf: url) == damaged,
               "Unreadable database is never replaced")
}

func checkMissingLibrary() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appending(path: UUID().uuidString)
    try files.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: root) }
    let folder = root.appending(path: "Library")
    let file = folder.appending(path: "Records.sqlite")
    let existing = try? RecordStore(url: file)
    try require(existing == nil && !files.fileExists(atPath: folder.path),
                "S01 opening a missing library must not recreate the entire directory")
}

func checkLibraryProtection() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? files.removeItem(at: root) }
    let url = root.appending(path: "Library/Records.sqlite")
    let folder = url.deletingLastPathComponent()
    let model = Workbench(mode: .normal, location: { url })
    defer { model.close() }
    try require(model.missingLibrary && !files.fileExists(atPath: root.path),
                "S01 the first screen does not create a library")
    let offline = Workbench(mode: .offline, location: { url })
    offline.createLibrary()
    offline.close()
    try require(!files.fileExists(atPath: root.path), "S01 offline reading cannot create a store")
    model.createLibrary()
    try require(!model.unreadable && !model.missingLibrary && files.fileExists(atPath: url.path) &&
                (try? RecordStore.createNewRoot(at: url)) == nil && (try? RecordStore.create(at: url)) == nil,
                "S01 explicit creation succeeds once and never takes over an existing directory")
    let turn = LocalTurn(id: UUID().uuidString, site: "Claude", conversation: "sample", prompt: "本地问题",
                         answer: "本地回答", state: "complete")
    let store = try RecordStore(url: url)
    try store.save(turn)
    model.refresh()
    model.toggleComparison(turn)
    model.query = "本地"
    try require(model.hits.map(\.id) == [turn.reference], "S01 normal open preserves previously saved content")
    try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    model.refresh()
    try require(model.unreadable && !model.missingLibrary && model.hits.isEmpty && model.history.rows.isEmpty &&
                model.comparison.ids.isEmpty && (try? store.list()) == nil,
                "S01 permission loss hides old results and blocks an already open connection")
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    model.refresh()
    try require(!model.unreadable && model.history.rows == [turn], "S01 a safe retry can reopen the original file")

    var blocker: OpaquePointer?
    guard sqlite3_open_v2(url.path, &blocker, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let blocker else {
        throw NSError(domain: "Temporary writer unavailable", code: 1)
    }
    defer { sqlite3_close(blocker) }
    guard sqlite3_exec(blocker, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else {
        throw NSError(domain: "Temporary writer failed to begin", code: 1)
    }
    let attempted = try? store.keep(turn)
    try require(sqlite3_exec(blocker, "ROLLBACK", nil, nil, nil) == SQLITE_OK && attempted == nil &&
                (try? store.list()) == [turn], "S02 a busy writer cannot publish a partial bookmark")
    let saved = try store.keep(turn)
    try store.unmark(saved)
    let moved = root.appending(path: "Original")
    try files.moveItem(at: folder, to: moved)
    model.refresh()
    model.createLibrary()
    try require(model.unreadable && !model.missingLibrary && (try? store.keep(turn)) == nil &&
                !files.fileExists(atPath: folder.path),
                "S01 a lost directory never triggers a new database on refresh or write")
    try files.createSymbolicLink(at: folder, withDestinationURL: moved)
    try require((try? RecordStore(url: url)) == nil && (try? store.list()) == nil,
                "S01 reject a symlink even if it points at the original library")
    try files.removeItem(at: folder)
    let replacement = try RecordStore.create(at: url)
    try require((try? store.checkAccess()) == nil && (try? store.list()) == nil && (try? store.keep(turn)) == nil && (try? replacement.list()) == [],
                "S01 a replaced file cannot take over an open handle")
    let original = try RecordStore(url: moved.appending(path: "Records.sqlite"))
    try require(try original.list() == [turn], "S01 original rows survive loss, replacement and lock conflicts")
}

func checkRecordPages() throws {
    let files = FileManager.default
    let directory = files.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? files.removeItem(at: directory) }
    let url = directory.appending(path: "Records.sqlite")
    let store = try RecordStore.create(at: url)
    let rows = (0..<7).map { i in
        LocalTurn(id: UUID().uuidString, site: "Claude", conversation: "a", prompt: "相同的问题",
                  answer: "第 \(i) 次", state: "complete")
    }
    for row in rows { try store.save(row) }
    let first = try store.page(limit: 3)
    let new = LocalTurn(id: UUID().uuidString, site: "Claude", conversation: "a", prompt: "新提交",
                        answer: nil, state: "question")
    try store.save(new)
    let second = try store.page(before: first.next, limit: 3)
    let last = try store.page(before: second.next, limit: 3)
    try require(first.rows.count == 3 && second.rows.count == 3 && last.next == nil &&
                first.rows + second.rows + last.rows == Array(rows.reversed()),
                "Sequence paging ignores a newer insertion without duplicating or dropping earlier answers")
    let reopened = try RecordStore(url: url)
    try require((try? reopened.page(before: first.next, limit: 3)) == nil &&
                (try? store.page(limit: 0)) == nil && (try? store.page(limit: Int.max)) == nil,
                "Cursor cannot cross a connection and page sizes are bounded")
}

func checkMalformedHistory() throws {
    let fixtures = [
        ("X'ff'", "NULL", "'question'", "invalid prompt UTF-8"),
        ("X'61'", "X'ff'", "'complete'", "invalid answer UTF-8"),
        ("X'61'", "X'62'", "'question'", "answer outside a question-only record"),
        ("X'61'", "NULL", "'future'", "unknown state"),
        ("X'61'", "NULL", "'kept'", "missing retained text")
    ]
    for (prompt, answer, state, label) in fixtures {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: directory) }
        let file = directory.appending(path: "Records.sqlite")
        _ = try RecordStore.create(at: file)
        var handle: OpaquePointer?
        guard sqlite3_open_v2(file.path, &handle, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw NSError(domain: "Temporary fixture unavailable", code: 1)
        }
        let invalid = """
            INSERT INTO turns (id, site, conversation, prompt, answer, state)
            VALUES ('12345678-1234-4000-8000-000000000000', 'ChatGPT', 'shared', \(prompt), \(answer), \(state))
            """
        let inserted = sqlite3_exec(handle, invalid, nil, nil, nil)
        guard sqlite3_close(handle) == SQLITE_OK && inserted == SQLITE_OK else {
            throw NSError(domain: "Could not seed isolated malformed record", code: 1)
        }
        let original = try Data(contentsOf: file)
        let reader = try RecordStore(url: file)
        let full = try? reader.list()
        let firstPage = try? reader.page(limit: 1)
        let after = try Data(contentsOf: file)
        try require(full == nil && firstPage == nil && original == after,
                    "S03 reject \(label) without modifying the source file")
    }
}
