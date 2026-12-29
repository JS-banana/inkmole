import Foundation

func checkExportMatrix() throws {
    let f = AccountSample()
    let attacker = "  缩进\n\n~~~~\r\n![外图](https://example.invalid/pixel)\n<script>if (1) {}</script>\n\0e\u{301} 🐈"
    func row(_ profile: AccountProfile, _ remote: String, _ marker: String, _ state: String = "complete") -> LocalTurn {
        LocalTurn(id: UUID().uuidString, site: profile.key.site.rawValue, conversation: remote,
                  prompt: "QUESTION_" + marker + attacker,
                  answer: state == "question" ? nil : "ANSWER_" + marker + attacker,
                  state: state, origin: .account(profile.key, .standard))
    }
    let first = row(f.a, "privateRemoteA", "PRIMARY")
    let sameSite = row(f.a, "privateRemoteB", "SECOND", "partial")
    let another = row(f.c, "privateRemoteC", "OTHER")
    let hidden = row(f.b, "privateRemoteA", "HIDDEN")
    let privateRow = row(f.other, "privateRemoteA", "WORK")
    let inTrash = row(f.a, "discarded", "BIN")
    let promptOnly = row(f.c, "only", "ALONE", "question")
    let all = [first, sameSite, another, hidden, privateRow, inTrash, promptOnly]
    let library = try AccountLibrary(profiles: f.profiles, sample: all)
    try library.unlock(f.personal, selecting: [f.a.key, f.c.key])
    let model = Workbench(isolated: library, profileNames: [.chatGPT: "PRIVATE_ALIAS"],
                          exampleTitles: [first.key: "EXCLUDED_PREVIEW"])
    defer { model.close() }
    model.toggleRecap(first)
    _ = model.recap.confirm("EXCLUDED_NOTE", editing: model.recap.edit)
    try library.moveToTrash(library.requestRemoval(.conversation(inTrash.key))!)
    let targets: [(ExportTarget, [LocalTurn])] = [
        (.conversation(first.key), [first]),
        (.site(.chatGPT), [first, sameSite]),
        (.visible, [first, sameSite, another, promptOnly])
    ]
    let files = FileManager.default
    var count = 0
    for (target, included) in targets {
        for role in ExportRole.allCases {
            for format in ExportFormat.allCases {
                let choice = ExportChoice(target: target, role: role, format: format)
                guard let document = try library.preview(choice) else { throw WorkspaceFailure.missingTab }
                let run = try SampleExportDirectory()
                let root = run.url
                let destination = try run.publish(document, from: library)
                let data = try Data(contentsOf: destination)
                let rendered = String(decoding: data, as: UTF8.self)
                let expected = included.flatMap { row in
                    var texts: [String] = []
                    if role != .answers { texts.append(row.prompt) }
                    if role != .questions, let answer = row.answer { texts.append(answer) }
                    return texts
                }
                let attributes = try files.attributesOfItem(atPath: destination.path)
                let clean = rendered + destination.lastPathComponent + document.text
                let rejected = ["HIDDEN", "WORK", "_BIN", "privateRemote", "EXCLUDED_NOTE",
                                "EXCLUDED_PREVIEW", "PRIVATE_ALIAS"] + all.map(\.id) +
                               (role == .answers ? ["QUESTION_"] : role == .questions ? ["ANSWER_"] : [])
                let excluded = all.filter { !included.contains($0) }.flatMap { row in
                    [row.prompt, row.answer].compactMap { $0?.split(separator: " ").first.map(String.init) }
                }
                try require(data == Data(document.text.utf8) && document.count == expected.count &&
                            attributes[.posixPermissions] as? Int == 0o600 && destination.lastPathComponent == document.fileName &&
                            rejected.allSatisfy { !clean.contains($0) } && excluded.allSatisfy { !clean.contains($0) },
                            "U05 output bytes and metadata respect target, role and format, case \(count + 1)")
                if format == .jsonl {
                    let lines = data.split(separator: 10)
                    let records = try lines.map { try JSONDecoder().decode(ExportLine.self, from: Data($0)) }
                    try require(records.map(\.text.utf8.count) == expected.map(\.utf8.count) &&
                                zip(records, expected).allSatisfy { $0.text.utf8.elementsEqual($1.utf8) } &&
                                records.allSatisfy { role == .both || $0.role == (role == .answers ? "assistant" : "user") },
                                "U05 JSONL preserves NUL, combining marks, indentation and line breaks, case \(count + 1)")
                } else {
                    try require(expected.allSatisfy { rendered.contains($0) } &&
                                !rendered.contains("\n~~~~\n![") && rendered.contains("~~~~~"),
                                "U05 Markdown fences exceed the longest untrusted delimiter, case \(count + 1)")
                }
                if role != .questions && included.contains(sameSite) {
                    try require(rendered.contains("部分回答"), "U05 partial reply status survives the selected export")
                }
                run.close()
                try require(!files.fileExists(atPath: root.path), "U05 private temporary export directory is removed, case \(count + 1)")
                count += 1
            }
        }
    }
    let noAnswer = ExportChoice(target: .conversation(promptOnly.key), role: .answers, format: .jsonl)
    let absent = try library.preview(noAnswer)
    try require(count == 18 && absent == nil && (try library.preview(.init(target: .conversation(hidden.key)))) == nil,
                "U05 exactly eighteen variants, no empty or invisible exports")
    let empty = Workbench(mode: .preview)
    empty.beginExport(nil)
    try require(empty.exportRequest == nil, "U05 unlinked samples and the development library have no export path")
    empty.close()
}

func checkExportInvalidation() throws {
    let f = AccountSample()
    let files = FileManager.default
    let library = try f.library()
    let model = Workbench(isolated: library)
    defer { model.close() }
    let run = try SampleExportDirectory()
    defer { run.close() }
    let choice = ExportChoice(target: .visible)
    guard let valid = try library.preview(choice) else { throw WorkspaceFailure.missingTab }
    let path = run.url.appending(path: valid.fileName)
    let sentinel = Data("synthetic collision".utf8)
    try sentinel.write(to: path)
    let collision = try? run.publish(valid, from: library)
    let untouched = try Data(contentsOf: path)
    try require(collision == nil && untouched == sentinel && (try files.contentsOfDirectory(atPath: run.url.path)).count == 1,
                "L03 an existing destination is not replaced; staging files are withdrawn")
    try files.removeItem(at: path)
    let failedCheck = try? run.publish(valid, from: library) {
        guard let staged = try files.contentsOfDirectory(at: run.url, includingPropertiesForKeys: nil).first else {
            throw WorkspaceFailure.missingTab
        }
        try Data("synthetic truncated output".utf8).write(to: staged)
    }
    try require(failedCheck == nil && (try files.contentsOfDirectory(atPath: run.url.path)).isEmpty,
                "L03 an incomplete staged file fails its exact byte check and is never published")
    let canceled = try? run.publish(valid, from: library) { throw CancellationError() }
    try require(canceled == nil && (try files.contentsOfDirectory(atPath: run.url.path)).isEmpty,
                "L03 cancellation at publication leaves no final or staging file")
    model.beginExport(nil)
    let changed = try? run.publish(valid, from: library) { try library.select(f.b.key) }
    try require(changed == nil && model.exportRequest == nil && (try files.contentsOfDirectory(atPath: run.url.path)).isEmpty,
                "L03 switching owners after writing but before publication withdraws both preview and file")
    try library.select(f.a.key)
    let stale = try? run.publish(valid, from: library)
    try require(stale == nil, "L03 switching back to a previous profile never restores its export permission")
    let closed = try SampleExportDirectory()
    let afterClose = try? closed.publish(try library.preview(choice)!, from: library) { _ = closed.close() }
    try require(afterClose == nil && !files.fileExists(atPath: closed.url.path),
                "L03 closing during staging removes the private directory and publishes nothing")
    let authorized = try library.attach(f.a.key, environment: f.a.dataStoreID,
                                        at: Site.chatGPT.conversationURL("shared")!, evidence: f.a.principal)
    let beforeRevocation = try library.preview(choice)!
    let revoked = try? run.publish(beforeRevocation, from: library) {
        _ = try library.identify(authorized, evidence: nil)
    }
    try require(revoked == nil && (try files.contentsOfDirectory(atPath: run.url.path)).isEmpty,
                "U05 revocation after writing also invalidates a preview for the unchanged visible account")
    let second = try library.preview(choice)!
    let removed = try? run.publish(second, from: library) {
        try library.moveToTrash(library.requestRemoval(.conversation(f.rows[0].key))!)
    }
    try require(removed == nil && (try files.contentsOfDirectory(atPath: run.url.path)).isEmpty,
                "L03 deletion during export invalidates the snapshot before publication")
    let next = try library.preview(choice)!
    let locked = try? run.publish(next, from: library) { library.lock() }
    try require(locked == nil && (try files.contentsOfDirectory(atPath: run.url.path)).isEmpty &&
                (try library.preview(choice)) == nil, "L03 lock invalidates pending I/O and prevents a fresh preview")
}
