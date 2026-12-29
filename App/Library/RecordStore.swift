import Foundation
import SQLite3

nonisolated struct LocalTurn: Equatable, Identifiable, Sendable {
    let id: String
    let site: String
    let conversation: String
    let prompt: String
    let answer: String?
    let state: String
    let origin: RecordOrigin

    init(id: String, site: String, conversation: String, prompt: String, answer: String?,
         state: String, origin: RecordOrigin = .unlinked) {
        self.id = id
        self.site = site
        self.conversation = conversation
        self.prompt = prompt
        self.answer = answer
        self.state = state
        self.origin = origin
    }

    func updating(answer: String?, state: String) -> LocalTurn {
        LocalTurn(id: id, site: site, conversation: conversation, prompt: prompt,
                  answer: answer, state: state, origin: origin)
    }

    // Swift String equality treats different UTF-8 encodings as canonically equivalent.
    static func == (lhs: LocalTurn, rhs: LocalTurn) -> Bool {
        lhs.reference == rhs.reference && lhs.state == rhs.state &&
        lhs.prompt.utf8.elementsEqual(rhs.prompt.utf8) &&
        (lhs.answer == nil) == (rhs.answer == nil) && (lhs.answer ?? "").utf8.elementsEqual((rhs.answer ?? "").utf8)
    }

    var validContent: Bool {
        !prompt.isEmpty &&
            ((["pending", "question"].contains(state) && answer == nil) ||
             (["partial", "complete", "kept"].contains(state) && answer?.isEmpty == false))
    }

    var finished: Bool { state == "complete" || state == "kept" }
    var savedLabel: String {
        switch state {
        case "kept": "精选回答"
        case "complete": "已保存"
        case "partial": "部分回答"
        case "question": "仅存提问"
        case "removed": "回答已移除"
        default: "未确认回答"
        }
    }
}

@MainActor
final class RecordStore {
    private enum Failure: Error { case unavailable, invalidTurn, conflictingUpdate, unreadable }
    var onCommit: ((LocalTurn) -> Void)?
    private let db: OpaquePointer

    private let url: URL
    private let identity: FileIdentity
    private let connectionID = UUID()

    private struct FileIdentity: Equatable {
        let volume: UInt64
        let inode: UInt64

        init(_ url: URL) throws {
            let manager = FileManager.default
            let directory = url.deletingLastPathComponent()
            let parent = try manager.attributesOfItem(atPath: directory.deletingLastPathComponent().path)
            let folder = try manager.attributesOfItem(atPath: directory.path)
            let file = try manager.attributesOfItem(atPath: url.path)
            guard parent[.type] as? FileAttributeType == .typeDirectory,
                  folder[.type] as? FileAttributeType == .typeDirectory,
                  folder[.ownerAccountID] as? UInt32 == geteuid(), folder[.posixPermissions] as? Int == 0o700,
                  file[.type] as? FileAttributeType == .typeRegular,
                  file[.ownerAccountID] as? UInt32 == geteuid(), file[.posixPermissions] as? Int == 0o600,
                  let volume = file[.systemNumber] as? UInt64, let inode = file[.systemFileNumber] as? UInt64
            else { throw Failure.unavailable }
            self.volume = volume
            self.inode = inode
        }
    }

    // Opening never has create privileges. A new store requires its own new directory.
    convenience init(url: URL) throws {
        try self.init(url: url, creating: false)
    }

    static func create(at url: URL) throws -> RecordStore {
        try RecordStore(url: url, creating: true)
    }

    private init(url: URL, creating: Bool) throws {
        let files = FileManager.default
        let directory = url.deletingLastPathComponent()
        if creating {
            let parent = directory.deletingLastPathComponent()
            guard try files.attributesOfItem(atPath: parent.path)[.type] as? FileAttributeType == .typeDirectory else {
                throw Failure.unavailable
            }
            try files.createDirectory(at: directory, withIntermediateDirectories: false,
                                      attributes: [.posixPermissions: 0o700])
            let fd = open(url.path, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
            guard fd >= 0, close(fd) == 0 else { throw Failure.unavailable }
        }
        self.url = url
        identity = try FileIdentity(url)
        guard let parent = realpath(directory.path, nil) else { throw Failure.unavailable }
        defer { free(parent) }
        let path = String(cString: parent) + "/" + url.lastPathComponent
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW
        var handle: OpaquePointer?
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw Failure.unavailable
        }
        do {
            guard try FileIdentity(url) == identity else { throw Failure.unavailable }
            let setup = creating ? """
                CREATE TABLE turns (
                    sequence INTEGER PRIMARY KEY, id TEXT UNIQUE NOT NULL COLLATE NOCASE,
                    site TEXT NOT NULL, conversation TEXT NOT NULL, prompt BLOB NOT NULL,
                    answer BLOB, state TEXT NOT NULL
                ) STRICT
                """ : "SELECT sequence, id, site, conversation, prompt, answer, state FROM turns LIMIT 0"
            guard sqlite3_db_readonly(handle, "main") == 0,
                  sqlite3_exec(handle, setup, nil, nil, nil) == SQLITE_OK else { throw Failure.unavailable }
        } catch {
            sqlite3_close(handle)
            throw error
        }
        db = handle
    }

    isolated deinit { sqlite3_close(db) }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard try FileIdentity(url) == identity else { throw Failure.unavailable }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw Failure.unavailable
        }
        return statement
    }

    /// Revalidate a cached handle before enabling observation. Do not open or create a replacement.
    func checkAccess() throws {
        let statement = try prepare("SELECT sequence FROM turns LIMIT 0")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_DONE else { throw Failure.unavailable }
    }

    /// Compare only on this handle. A data_version read also checks the pinned file identity.
    func dataVersion() throws -> Int64 {
        let statement = try prepare("PRAGMA data_version")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { throw Failure.unavailable }
        return sqlite3_column_int64(statement, 0)
    }

    func save(_ turn: LocalTurn) throws {
        guard turn.state != "kept" else { throw Failure.invalidTurn }
        try write(turn, action: .capture)
    }

    // A local bookmark can change the flag only on an already retained, byte-identical answer.
    func keep(_ completed: LocalTurn) throws -> LocalTurn {
        guard completed.state == "complete" else { throw Failure.invalidTurn }
        let kept = completed.updating(answer: completed.answer, state: "kept")
        try write(kept, action: .bookmark)
        return kept
    }

    func keepSelection(_ selection: ConfirmedSelection) throws -> LocalTurn {
        let turn = selection.turn
        guard turn.state == "complete" else { throw Failure.invalidTurn }
        let kept = turn.updating(answer: turn.answer, state: "kept")
        try write(kept, action: .confirm)
        return kept
    }

    // Unmarking preserves the selected text. It never purges a reply or edits its source.
    func unmark(_ turn: LocalTurn) throws {
        guard turn.state == "kept", turn.answer != nil else { throw Failure.invalidTurn }
        try write(turn.updating(answer: turn.answer, state: "complete"), action: .bookmark)
    }

    private enum Write { case capture, bookmark, confirm }

    private func write(_ turn: LocalTurn, action: Write) throws {
        // This schema cannot represent a profile. Dropping it here would falsely reassign a record.
        guard turn.origin == .unlinked, UUID(uuidString: turn.id) != nil, turn.id.utf8.count == 36,
              turn.site.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil,
              turn.conversation.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil,
              turn.validContent
        else { throw Failure.invalidTurn }

        let condition = action == .confirm ? "state = 'question' AND answer IS NULL AND ?6 = 'kept'" :
            "answer = ?5 AND ((state = 'complete' AND ?6 = 'kept') OR (state = 'kept' AND ?6 = 'complete'))"
        let selection = """
            UPDATE turns SET answer = ?5, state = ?6
            WHERE id = ?1 AND site = ?2 AND conversation = ?3 AND prompt = ?4 AND \(condition)
            """
        let statement = try prepare(action != .capture ? selection : """
            INSERT INTO turns (id, site, conversation, prompt, answer, state) VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET answer = excluded.answer, state = excluded.state
            WHERE site = excluded.site AND conversation = excluded.conversation AND prompt = excluded.prompt
              AND ((state = 'pending' AND excluded.state != 'question')
                   OR (state = excluded.state AND answer IS excluded.answer)
                   OR (state = 'partial' AND (excluded.state = 'complete'
                       OR length(excluded.answer) > length(answer))))
            """)
        defer { sqlite3_finalize(statement) }
        // Preserve exact UTF-8, including embedded NULs, without SQLite text comparisons.
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        func bindBody(_ value: String?, at index: Int32) -> Int32 {
            guard let value else { return sqlite3_bind_null(statement, index) }
            return value.withCString { sqlite3_bind_blob64(statement, index, $0, UInt64(value.utf8.count), copy) }
        }
        guard sqlite3_bind_text(statement, 1, turn.id, -1, copy) == SQLITE_OK,
              sqlite3_bind_text(statement, 2, turn.site, -1, copy) == SQLITE_OK,
              sqlite3_bind_text(statement, 3, turn.conversation, -1, copy) == SQLITE_OK,
              bindBody(turn.prompt, at: 4) == SQLITE_OK, bindBody(turn.answer, at: 5) == SQLITE_OK,
              sqlite3_bind_text(statement, 6, turn.state, -1, copy) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_DONE else { throw Failure.unavailable }
        guard sqlite3_changes(db) == 1 else { throw Failure.conflictingUpdate }
        onCommit?(turn)
    }

    struct Cursor {
        fileprivate let connection: UUID
        fileprivate let sequence: Int64
    }

    struct Page {
        let rows: [LocalTurn]
        let next: Cursor?
    }

    func list(in scope: (site: String, conversation: String)? = nil) throws -> [LocalTurn] {
        try readRows(in: scope, before: nil, limit: nil).rows
    }

    // One raw page of the unlinked table is not a complete thread or a search snapshot.
    func page(before cursor: Cursor? = nil, limit: Int) throws -> Page {
        guard (1...1_000).contains(limit), cursor == nil || cursor?.connection == connectionID else {
            throw Failure.invalidTurn
        }
        return try readRows(in: nil, before: cursor, limit: limit)
    }

    private func readRows(in scope: (site: String, conversation: String)?, before cursor: Cursor?, limit: Int?) throws -> Page {
        let filter = scope != nil ? "WHERE site = ?1 AND conversation = ?2" : cursor == nil ? "" : "WHERE sequence < ?1"
        let maximum = limit == nil ? "" : "LIMIT ?2"
        let statement = try prepare("""
            SELECT id, site, conversation, prompt, answer, state, sequence FROM turns
            \(filter) ORDER BY sequence DESC \(maximum)
            """)
        defer { sqlite3_finalize(statement) }
        if let scope {
            let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            guard sqlite3_bind_text(statement, 1, scope.site, -1, copy) == SQLITE_OK,
                  sqlite3_bind_text(statement, 2, scope.conversation, -1, copy) == SQLITE_OK
            else { throw Failure.unavailable }
        }
        if let cursor, sqlite3_bind_int64(statement, 1, cursor.sequence) != SQLITE_OK { throw Failure.unavailable }
        if let limit, sqlite3_bind_int64(statement, 2, Int64(limit + 1)) != SQLITE_OK { throw Failure.unavailable }
        func read(_ index: Int32) throws -> String {
            guard let bytes = sqlite3_column_blob(statement, index),
                  let value = String(bytes: UnsafeRawBufferPointer(start: bytes,
                    count: Int(sqlite3_column_bytes(statement, index))), encoding: .utf8) else {
                throw Failure.unreadable
            }
            return value
        }
        var turns: [LocalTurn] = []
        var lastSequence: Int64 = 0
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                if turns.count == limit {
                    return Page(rows: turns, next: Cursor(connection: connectionID, sequence: lastSequence))
                }
                let row = try LocalTurn(id: read(0), site: read(1), conversation: read(2), prompt: read(3),
                    answer: sqlite3_column_type(statement, 4) == SQLITE_NULL ? nil : read(4), state: read(5))
                guard row.validContent else { throw Failure.unreadable }
                turns.append(row)
                if limit != nil { lastSequence = sqlite3_column_int64(statement, 6) }
            case SQLITE_DONE: return Page(rows: turns, next: nil)
            default: throw Failure.unreadable
            }
        }
    }
}

extension RecordStore {
    // Missing files inside an existing root are a failure, not evidence of a new installation.
    static func rootIsAbsent(at url: URL) -> Bool {
        let root = url.deletingLastPathComponent().deletingLastPathComponent()
        let files = FileManager.default
        do {
            _ = try files.attributesOfItem(atPath: root.path)
            return false
        } catch let error as NSError {
            guard error.domain == NSCocoaErrorDomain,
                  [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(error.code) else { return false }
            let parent = try? files.attributesOfItem(atPath: root.deletingLastPathComponent().path)
            return parent?[.type] as? FileAttributeType == .typeDirectory
        }
    }

    static func createNewRoot(at url: URL) throws -> RecordStore {
        guard rootIsAbsent(at: url) else { throw Failure.unavailable }
        let root = url.deletingLastPathComponent().deletingLastPathComponent()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        return try create(at: url)
    }

    static let relativePath = "AmberKeeper Dev/Library/Records.sqlite"

    static var location: URL {
        get throws {
            let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: false)
            return support.appending(path: relativePath)
        }
    }
}
