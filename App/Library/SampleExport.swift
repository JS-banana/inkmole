import Darwin
import Foundation

enum ExportTarget: Hashable {
    case conversation(ConversationKey)
    case site(Site)
    case visible

    func includes(_ key: ConversationKey) -> Bool {
        switch self {
        case .conversation(let requested): key == requested
        case .site(let site): key.site == site.rawValue
        case .visible: true
        }
    }
}

enum ExportRole: String, CaseIterable {
    case questions = "仅我的消息"
    case answers = "仅助手回复"
    case both = "已保存的问答"
}

enum ExportFormat: String, CaseIterable {
    case markdown = "Markdown"
    case jsonl = "JSONL"
}

struct ExportChoice: Hashable {
    var target: ExportTarget
    var role: ExportRole = .questions
    var format: ExportFormat = .markdown
}

struct ExportRequest: Identifiable {
    let id = UUID()
    let current: ConversationKey?
    let initial: ExportTarget
    let revision: UUID
}

/// The encoded type is an allow-list, with no title, URL, owner ID, note or file metadata.
struct ExportLine: Codable {
    let conversation: Int
    let turn: Int
    let site: String
    let role: String
    let status: String
    let text: String

    var markdown: String {
        // Use a delimiter longer than any run in the original, including after a bare CR.
        // No reformatting or interpolation of message text into headings or active Markdown.
        var longest = 2, run = 0
        for byte in text.utf8 {
            run = byte == 126 ? run + 1 : 0
            longest = max(longest, run)
        }
        let fence = String(repeating: "~", count: longest + 1)
        let actor = role == "user" ? "我" : "助手"
        return "## \(conversation) · \(site) · 第 \(turn) 轮 · \(actor) · \(status)\n\n" +
            fence + "text\n" + text + "\n" + fence + "\n"
    }
}

struct SampleExport {
    fileprivate let revision: UUID
    let choice: ExportChoice
    let count: Int
    let text: String
    var fileName: String { choice.format == .jsonl ? "Inkmole.jsonl" : "Inkmole.md" }
}

extension AccountLibrary {
    func preview(_ choice: ExportChoice) throws -> SampleExport? {
        var lines: [ExportLine] = []
        var number = 0
        for thread in history.threads where choice.target.includes(thread.id) {
            guard case let .account(owner, _) = thread.id.origin, selected(owner.site) == owner else { throw Failure.denied }
            let start = lines.count
            for (offset, turn) in thread.turns.enumerated() {
                if choice.role != .answers {
                    let status: String
                    if choice.role == .both, turn.answer == nil {
                        switch turn.state {
                        case "removed": status = "回答已移除"
                        case "question": status = "仅存提问"
                        default: status = "回答未确认"
                        }
                    } else { status = "已保存" }
                    lines.append(ExportLine(conversation: number + 1, turn: offset + 1, site: owner.site.rawValue,
                                            role: "user", status: status, text: turn.prompt))
                }
                if choice.role != .questions, let body = turn.answer {
                    lines.append(ExportLine(conversation: number + 1, turn: offset + 1, site: owner.site.rawValue,
                                            role: "assistant", status: turn.state == "partial" ? "部分回答" : "已保存",
                                            text: body))
                }
            }
            if lines.count > start { number += 1 }
        }
        guard !lines.isEmpty else { return nil }
        let content: String
        switch choice.format {
        case .markdown: content = lines.map(\.markdown).joined(separator: "\n")
        case .jsonl:
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            content = try lines.map { String(decoding: try encoder.encode($0), as: UTF8.self) }.joined(separator: "\n") + "\n"
        }
        return SampleExport(revision: revision, choice: choice, count: lines.count, text: content)
    }
}

/// Synthetic rehearsal only. The caller cannot supply a path. Files are exclusive
/// to this private directory and are withdrawn when the check or sheet ends.
@MainActor
final class SampleExportDirectory {
    enum Failure: Error { case directory, stale, io, collision, mismatch }
    let url: URL
    private var directory: Int32
    private var ownedNames: Set<String> = []
    private var cleaned = false

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        guard mkdir(url.path, 0o700) == 0 else { throw Failure.directory }
        directory = open(url.path, O_RDONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW)
        guard directory >= 0 else {
            rmdir(url.path)
            throw Failure.directory
        }
    }

    isolated deinit { close() }

    @discardableResult
    func close() -> Bool {
        guard directory >= 0 else { return cleaned }
        for name in ownedNames { unlinkat(directory, name, 0) }
        ownedNames.removeAll()
        Darwin.close(directory)
        directory = -1
        cleaned = rmdir(url.path) == 0 || errno == ENOENT
        return cleaned
    }

    func publish(_ document: SampleExport, from library: AccountLibrary,
                 beforePublish: () throws -> Void = {}) throws -> URL {
        guard directory >= 0, document.revision == library.revision else { throw Failure.stale }
        try Task.checkCancellation()
        let staging = "." + UUID().uuidString
        let fd = openat(directory, staging, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure.io }
        ownedNames.insert(staging)
        defer {
            if directory >= 0 && ownedNames.contains(staging) && unlinkat(directory, staging, 0) == 0 {
                ownedNames.remove(staging)
            }
        }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        let bytes = Data(document.text.utf8)
        try file.write(contentsOf: bytes)
        try file.synchronize()
        try beforePublish()
        try Task.checkCancellation()
        guard directory >= 0, document.revision == library.revision else { throw Failure.stale }
        var original = stat(), candidate = stat()
        guard fstat(fd, &original) == 0,
              fstatat(directory, staging, &candidate, AT_SYMLINK_NOFOLLOW) == 0,
              original.st_dev == candidate.st_dev, original.st_ino == candidate.st_ino,
              candidate.st_nlink == 1, candidate.st_mode & 0o777 == 0o600 else { throw Failure.io }
        try file.seek(toOffset: 0)
        guard try file.readToEnd() == bytes else { throw Failure.mismatch }
        try file.close()
        guard renameatx_np(directory, staging, directory, document.fileName, UInt32(RENAME_EXCL)) == 0 else {
            throw errno == EEXIST ? Failure.collision : Failure.io
        }
        ownedNames.remove(staging)
        ownedNames.insert(document.fileName)
        return url.appending(path: document.fileName)
    }
}
