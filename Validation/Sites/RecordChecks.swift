import Foundation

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
        let store = try RecordStore(url: url)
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
