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
        write: @escaping Write = { data, url in
            try HistoryStorage.write(data, to: url)
        }
    ) {
        self.directory = directory
        self.indexURL = indexURL
        self.imagesDirectory = imagesDirectory
        self.queue = queue
        self.write = write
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
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .millisecondsSince1970
            if let data = try? encoder.encode(Snapshot(records: job.records)) {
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

    private struct Snapshot: Codable {
        var records: [ClipboardRecord]
    }
}
