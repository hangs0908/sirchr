import Foundation
import os

/// Serial background writer for `history.json`. Callers pass snapshot values only.
struct HistoryIndexWriter: Sendable {
    typealias Write = @Sendable (Data, URL) throws -> Void

    struct Job: Sendable {
        var records: [ClipboardRecord]
        var imageDeletes: [URL]
    }

    private struct State: Sendable {
        var pending: Job?
        var scheduled = false
    }

    private let queue: DispatchQueue
    private let state: OSAllocatedUnfairLock<State>
    private let indexURL: URL
    private let directory: URL
    private let imagesDirectory: URL
    private let write: Write

    init(
        directory: URL,
        indexURL: URL,
        imagesDirectory: URL,
        queue: DispatchQueue = DispatchQueue(label: "sirchr.history-write", qos: .utility),
        write: Write? = nil
    ) {
        self.directory = directory
        self.indexURL = indexURL
        self.imagesDirectory = imagesDirectory
        self.queue = queue
        self.write = write ?? { data, url in
            try writeHistoryIndexFile(data, to: url)
        }
        self.state = OSAllocatedUnfairLock(initialState: State())
    }

    func enqueue(records: [ClipboardRecord], imageDeletes: [URL]) {
        let shouldSchedule = state.withLock { state -> Bool in
            if var pending = state.pending {
                pending.records = records
                pending.imageDeletes.append(contentsOf: imageDeletes)
                state.pending = pending
            } else {
                state.pending = Job(records: records, imageDeletes: imageDeletes)
            }
            if state.scheduled {
                return false
            }
            state.scheduled = true
            return true
        }
        guard shouldSchedule else { return }
        let writer = self
        queue.async {
            writer.drain()
        }
    }

    func flush() {
        queue.sync {
            drain()
        }
    }

    private func drain() {
        while true {
            let job = state.withLock { state -> Job? in
                guard let pending = state.pending else {
                    state.scheduled = false
                    return nil
                }
                state.pending = nil
                return pending
            }
            guard let job else { return }

            var wrote = false
            if let data = try? HistoryIndexEncoding.data(for: job.records) {
                do {
                    try write(data, indexURL)
                    HistoryStorage.restrictDirectory(directory)
                    HistoryStorage.restrictDirectory(imagesDirectory)
                    wrote = true
                } catch {
                    wrote = false
                }
            }
            if wrote {
                for url in job.imageDeletes {
                    try? FileManager.default.removeItem(at: url)
                }
            } else {
                let shouldRetry = state.withLock { state -> Bool in
                    if var pending = state.pending {
                        pending.imageDeletes.insert(contentsOf: job.imageDeletes, at: 0)
                        state.pending = pending
                        return true
                    }
                    state.pending = job
                    state.scheduled = false
                    return false
                }
                if shouldRetry {
                    let writer = self
                    queue.async {
                        writer.drain()
                    }
                }
                return
            }
        }
    }

}

/// Writes `history.json`. Kept file-private so only this file can save the index.
private func writeHistoryIndexFile(_ data: Data, to url: URL) throws {
    try data.write(to: url, options: .atomic)
    HistoryStorage.restrictFile(url)
}

/// Encodes known records normally and writes unknown records from their original JSON.
enum HistoryIndexEncoding {
    static func data(for records: [ClipboardRecord]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        var items: [Any] = []
        for record in records {
            if case .unknown(let original) = record.kind {
                items.append(try unknownObject(record, original: original))
            } else {
                let encoded = try encoder.encode(record)
                items.append(try JSONSerialization.jsonObject(with: encoded))
            }
        }
        let root: [String: Any] = ["records": items]
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    private static func unknownObject(_ record: ClipboardRecord, original: Data) throws -> [String: Any] {
        guard var object = try JSONSerialization.jsonObject(with: original) as? [String: Any] else {
            throw ClipboardHistoryStore.StoreError.unreadableHistory
        }
        object["id"] = record.id.uuidString
        object["copiedAt"] = milliseconds(record.copiedAt)
        object["pinned"] = record.pinned
        if record.pinned, let pinnedAt = record.pinnedAt {
            object["pinnedAt"] = milliseconds(pinnedAt)
        } else {
            object.removeValue(forKey: "pinnedAt")
        }
        return object
    }

    private static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded(.towardZero))
    }
}
