import Foundation

/// A single pinned connection, one published value and at most one projection in flight.
/// Only successfully committed rows are staged. Never carry a handle across executors.
@MainActor
final class HistoryFeed {
    enum Update { case loading, ready(History), unavailable }
    var onUpdate: ((Update) -> Void)?
    private let store: RecordStore
    private var version: Int64?
    private var snapshot: History?
    private var pending: [LocalTurn] = []
    private var worker: Task<Void, Never>?
    private var loading = false
    private var closed = false

    init(store: RecordStore) {
        self.store = store
        store.onCommit = { [weak self] in self?.committed($0) }
    }

    func refresh() throws {
        guard !closed else { return }
        do {
            // SQLite changes data_version for other connections only. This connection
            // notifies us after a successful write, never on a status or a failed save.
            let current = try store.dataVersion()
            guard version != current else { return }
            try load(current)
        } catch {
            fail()
            throw error
        }
    }

    private func load(_ current: Int64) throws {
        worker?.cancel()
        worker = nil
        pending.removeAll()
        version = current
        snapshot = nil
        let first = try store.page(limit: 512)
        guard let cursor = first.next else {
            publish(History(first.rows))
            return
        }
        loading = true
        onUpdate?(.loading)
        worker = Task { [weak self] in
            guard let self else { return }
            do {
                var rows = first.rows
                var next: RecordStore.Cursor? = cursor
                var slice = ContinuousClock.now
                while let cursor = next {
                    try Task.checkCancellation()
                    let page = try store.page(before: cursor, limit: 512)
                    rows.append(contentsOf: page.rows)
                    next = page.next
                    if slice.duration(to: .now) >= .milliseconds(4) {
                        try await Task.sleep(for: .milliseconds(1))
                        slice = .now
                    }
                }
                let history = await History.project(rows)
                try Task.checkCancellation()
                guard try unchanged() else { return }
                loading = false
                worker = nil
                if pending.isEmpty { publish(history) }
                else { snapshot = history; drain() }
            } catch {
                if !Task.isCancelled { fail() }
            }
        }
    }

    private func committed(_ row: LocalTurn) {
        guard !closed, version != nil else { return }
        pending.append(row)
        if !loading && worker == nil { drain() }
    }

    private func drain() {
        guard let previous = snapshot, !pending.isEmpty, !closed else { return }
        if previous.rows.count <= 512 {
            let changes = takePending()
            publish(previous.applying(changes))
            return
        }
        worker = Task { [weak self] in
            guard let self else { return }
            do {
                // A confirmed question and its first fragment often arrive in one poll.
                try await Task.sleep(for: .milliseconds(24))
                let history = await previous.updating(takePending())
                try Task.checkCancellation()
                guard try unchanged() else { return }
                worker = nil
                publish(history)
                if !pending.isEmpty { drain() }
            } catch {
                if !Task.isCancelled { fail() }
            }
        }
    }

    private func takePending() -> [LocalTurn] {
        defer { pending.removeAll() }
        return pending
    }

    private func unchanged() throws -> Bool {
        let latest = try store.dataVersion()
        if latest == version { return true }
        // load replaces the worker, canceling the caller. Do not let that cancellation
        // swallow a failure opening the new snapshot.
        do { try load(latest) } catch { fail() }
        return false
    }

    private func publish(_ history: History) {
        loading = false
        snapshot = history
        onUpdate?(.ready(history))
    }

    private func fail() {
        worker?.cancel()
        worker = nil
        version = nil
        loading = false
        snapshot = nil
        pending.removeAll()
        onUpdate?(.unavailable)
    }

    func close() {
        closed = true
        store.onCommit = nil
        onUpdate = nil
        fail()
    }
}
