import Foundation
import SQLite3

struct LocalTurn: Equatable {
    let id: String
    let site: String
    let conversation: String
    let prompt: String
    let answer: String?
    let state: String
}

@MainActor
final class RecordStore {
    private enum Failure: Error { case unavailable, invalidTurn, conflictingUpdate, unreadable }
    private let db: OpaquePointer

    init(url: URL) throws {
        let files = FileManager.default
        let directory = url.deletingLastPathComponent()
        let firstUse = !files.fileExists(atPath: directory.path)
        if firstUse {
            try files.createDirectory(at: directory, withIntermediateDirectories: true,
                                      attributes: [.posixPermissions: 0o700])
        } else {
            let folder = try files.attributesOfItem(atPath: directory.path)
            let file = try files.attributesOfItem(atPath: url.path)
            guard folder[.type] as? FileAttributeType == .typeDirectory,
                  folder[.posixPermissions] as? Int == 0o700,
                  file[.type] as? FileAttributeType == .typeRegular,
                  file[.posixPermissions] as? Int == 0o600 else { throw Failure.unavailable }
        }
        // Only a new, dedicated directory permits creation. A missing database is an error on reopen.
        guard let parent = realpath(directory.path, nil) else { throw Failure.unavailable }
        defer { free(parent) }
        let path = String(cString: parent) + "/" + url.lastPathComponent
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW | (firstUse ? SQLITE_OPEN_CREATE : 0)
        var handle: OpaquePointer?
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw Failure.unavailable
        }
        do {
            if firstUse { try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path) }
            let setup = firstUse ? """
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
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw Failure.unavailable
        }
        return statement
    }

    func save(_ turn: LocalTurn) throws {
        guard UUID(uuidString: turn.id) != nil, turn.id.utf8.count == 36,
              turn.site.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil,
              turn.conversation.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil,
              !turn.prompt.isEmpty,
              (turn.state == "pending" && turn.answer == nil)
              || (["partial", "complete"].contains(turn.state) && turn.answer?.isEmpty == false)
        else { throw Failure.invalidTurn }

        let statement = try prepare("""
            INSERT INTO turns (id, site, conversation, prompt, answer, state) VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET answer = excluded.answer, state = excluded.state
            WHERE site = excluded.site AND conversation = excluded.conversation AND prompt = excluded.prompt
              AND (state = 'pending'
                   OR (state = excluded.state AND answer = excluded.answer)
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
    }

    func list(in scope: (site: String, conversation: String)? = nil) throws -> [LocalTurn] {
        let filter = scope == nil ? "" : "WHERE site = ? AND conversation = ?"
        let statement = try prepare("""
            SELECT id, site, conversation, prompt, answer, state FROM turns \(filter) ORDER BY sequence DESC
            """)
        defer { sqlite3_finalize(statement) }
        if let scope {
            let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            guard sqlite3_bind_text(statement, 1, scope.site, -1, copy) == SQLITE_OK,
                  sqlite3_bind_text(statement, 2, scope.conversation, -1, copy) == SQLITE_OK
            else { throw Failure.unavailable }
        }
        func read(_ index: Int32) throws -> String {
            guard let bytes = sqlite3_column_blob(statement, index),
                  let value = String(bytes: UnsafeRawBufferPointer(start: bytes,
                    count: Int(sqlite3_column_bytes(statement, index))), encoding: .utf8) else {
                throw Failure.unreadable
            }
            return value
        }
        var turns: [LocalTurn] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                turns.append(try LocalTurn(id: read(0), site: read(1), conversation: read(2), prompt: read(3),
                    answer: sqlite3_column_type(statement, 4) == SQLITE_NULL ? nil : read(4), state: read(5)))
            case SQLITE_DONE: return turns
            default: throw Failure.unreadable
            }
        }
    }
}
