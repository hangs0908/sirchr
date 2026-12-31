import XCTest
import os
@testable import SirchrCore

final class ClipboardHistoryLimitTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-limit-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func testTextLargerThanOneMegabyteIsNotStoredOrTruncated() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let oversized = String(repeating: "a", count: ClipboardHistoryStore.maxTextUTF8Bytes + 1)
        XCTAssertEqual(oversized.utf8.count, ClipboardHistoryStore.maxTextUTF8Bytes + 1)

        XCTAssertThrowsError(try store.addText(oversized, sourceApp: "메모")) { error in
            XCTAssertEqual(error as? ClipboardHistoryStore.StoreError, .textTooLarge)
        }
        XCTAssertTrue(store.records.isEmpty)
        store.flush()
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("history.json").path)
        )
    }

    func testTextAtOrBelowOneMegabyteIsStored() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let under = String(repeating: "b", count: ClipboardHistoryStore.maxTextUTF8Bytes - 1)
        let exact = String(repeating: "c", count: ClipboardHistoryStore.maxTextUTF8Bytes)
        XCTAssertEqual(under.utf8.count, ClipboardHistoryStore.maxTextUTF8Bytes - 1)
        XCTAssertEqual(exact.utf8.count, ClipboardHistoryStore.maxTextUTF8Bytes)

        let underRecord = try store.addText(under, sourceApp: "메모")
        let exactRecord = try store.addText(exact, sourceApp: "메모")
        XCTAssertEqual(underRecord.byteCount, ClipboardHistoryStore.maxTextUTF8Bytes - 1)
        XCTAssertEqual(exactRecord.byteCount, ClipboardHistoryStore.maxTextUTF8Bytes)
        XCTAssertEqual(store.records.map(\.text), [exact, under])

        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.map(\.byteCount), [
            ClipboardHistoryStore.maxTextUTF8Bytes,
            ClipboardHistoryStore.maxTextUTF8Bytes - 1
        ])
        XCTAssertEqual(reloaded.records.first?.text?.utf8.count, ClipboardHistoryStore.maxTextUTF8Bytes)
    }

    func testUTF8ByteCountIsTheLimitNotCharacterCount() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let hangul = String(repeating: "가", count: (ClipboardHistoryStore.maxTextUTF8Bytes / 3) + 1)
        XCTAssertGreaterThan(hangul.utf8.count, ClipboardHistoryStore.maxTextUTF8Bytes)
        XCTAssertLessThan(hangul.count, ClipboardHistoryStore.maxTextUTF8Bytes)

        XCTAssertThrowsError(try store.addText(hangul, sourceApp: "메모"))
        XCTAssertTrue(store.records.isEmpty)
    }

    func testConsecutiveCopiesKeepNewestWriteAfterFlush() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let first = String(repeating: "1", count: 8_192)
        let second = String(repeating: "2", count: 4_096)
        _ = try store.addText(first, sourceApp: "메모")
        _ = try store.addText(second, sourceApp: "Safari")
        _ = try store.addText("셋째", sourceApp: "메모")
        store.flush()

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.map(\.text), ["셋째", second, first])
        XCTAssertEqual(reloaded.records.map(\.sourceApp), ["메모", "Safari", "메모"])
    }

    func testFlushWritesTheLastCopyBeforeReload() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        _ = try store.addText("종료 직전", sourceApp: "메모")
        store.flush()

        let index = directory.appendingPathComponent("history.json")
        let saved = try String(contentsOf: index, encoding: .utf8)
        XCTAssertTrue(saved.contains("종료 직전"))

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.map(\.text), ["종료 직전"])
    }

    func testAddTextReturnsBeforeHistoryWriteFinishes() throws {
        let probe = HistoryWriteProbe(delay: 0.4)
        let store = try ClipboardHistoryStore(directory: directory, writeHistory: probe.write)

        let oversized = String(repeating: "z", count: ClipboardHistoryStore.maxTextUTF8Bytes + 1)
        XCTAssertThrowsError(try store.addText(oversized, sourceApp: "메모"))
        XCTAssertTrue(store.records.isEmpty)

        var elapsed = 0.0
        let returned = expectation(description: "addText returned")
        DispatchQueue.main.async {
            let start = CFAbsoluteTimeGetCurrent()
            _ = try? store.addText("디스크를 기다리지 않음", sourceApp: "메모")
            elapsed = CFAbsoluteTimeGetCurrent() - start
            returned.fulfill()
        }
        wait(for: [returned], timeout: 2)
        XCTAssertLessThan(elapsed, 0.2)
        XCTAssertFalse(probe.finished)
        XCTAssertEqual(store.records.map(\.text), ["디스크를 기다리지 않음"])

        store.flush()
        XCTAssertTrue(probe.finished)
        XCTAssertFalse(probe.wroteOnMain)
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.map(\.text), ["디스크를 기다리지 않음"])
        XCTAssertFalse(reloaded.records.contains { ($0.text?.utf8.count ?? 0) > ClipboardHistoryStore.maxTextUTF8Bytes })
    }

    func testHistoryWriteRunsOffMainAndAddTextDoesNotWait() throws {
        let probe = HistoryWriteProbe(delay: 0.4)
        let store = try ClipboardHistoryStore(directory: directory, writeHistory: probe.write)

        var elapsed = 0.0
        let returned = expectation(description: "addText returned")
        DispatchQueue.main.async {
            let start = CFAbsoluteTimeGetCurrent()
            _ = try? store.addText("메인에서 복사", sourceApp: "메모")
            elapsed = CFAbsoluteTimeGetCurrent() - start
            returned.fulfill()
        }
        wait(for: [returned], timeout: 2)
        XCTAssertLessThan(elapsed, 0.2)
        XCTAssertFalse(probe.wroteOnMain)

        store.flush()
        XCTAssertFalse(probe.wroteOnMain)
        XCTAssertGreaterThan(probe.writeCount, 0)
        XCTAssertTrue(probe.finished)
    }

    func testBlockedWriterCoalescesCopiesAndKeepsLatestSnapshot() throws {
        let probe = HistoryWriteProbe(blockFirstWrite: true)
        defer { probe.release() }
        let store = try ClipboardHistoryStore(directory: directory, writeHistory: probe.write)
        let copies = 20

        let firstReturned = expectation(description: "first addText returned")
        DispatchQueue.main.async {
            _ = try? store.addText("copy-0", sourceApp: "메모")
            firstReturned.fulfill()
        }
        wait(for: [firstReturned], timeout: 2)
        XCTAssertEqual(probe.entered.wait(timeout: .now() + 2), .success)

        for index in 1..<copies {
            _ = try store.addText("copy-\(index)", sourceApp: "메모")
        }
        XCTAssertEqual(store.records.first?.text, "copy-\(copies - 1)")
        XCTAssertEqual(probe.writeCount, 1)

        probe.release()
        store.flush()
        XCTAssertLessThan(probe.writeCount, copies)
        XCTAssertLessThanOrEqual(probe.writeCount, 3)

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.first?.text, "copy-\(copies - 1)")
        XCTAssertEqual(reloaded.records.count, copies)
        XCTAssertEqual(reloaded.records.map(\.text), (0..<copies).reversed().map { "copy-\($0)" })
    }

    func testAddFilesPinAndClearReturnBeforeHistoryWriteFinishes() throws {
        let file = directory.appendingPathComponent("note.txt")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("note".utf8).write(to: file)

        try assertMainCallDoesNotWaitForWrite { store in
            _ = try store.addFiles([file.path], sourceApp: "Finder")
        }
        try assertMainCallDoesNotWaitForWrite(
            setup: { store in
                _ = try store.addText("고정할 글", sourceApp: "메모")
            },
            body: { store in
                let id = try XCTUnwrap(store.records.first?.id)
                try store.togglePin(id: id)
            }
        )
        try assertMainCallDoesNotWaitForWrite(
            setup: { store in
                _ = try store.addText("비울 글", sourceApp: "메모")
            },
            body: { store in
                try store.clearUnpinned()
            }
        )
    }

    private func assertMainCallDoesNotWaitForWrite(
        setup: ((ClipboardHistoryStore) throws -> Void)? = nil,
        body: @escaping (ClipboardHistoryStore) throws -> Void
    ) throws {
        let probe = HistoryWriteProbe(delay: 0.4)
        let store = try ClipboardHistoryStore(directory: directory, writeHistory: probe.write)
        if let setup {
            try setup(store)
            store.flush()
            probe.resetFinished()
        }

        var elapsed = 0.0
        var callError: Error?
        let returned = expectation(description: "main call returned")
        DispatchQueue.main.async {
            let start = CFAbsoluteTimeGetCurrent()
            do {
                try body(store)
            } catch {
                callError = error
            }
            elapsed = CFAbsoluteTimeGetCurrent() - start
            returned.fulfill()
        }
        wait(for: [returned], timeout: 2)
        XCTAssertNil(callError)
        XCTAssertLessThan(elapsed, 0.2)
        XCTAssertFalse(probe.finished)
        XCTAssertFalse(probe.wroteOnMain)

        store.flush()
        XCTAssertTrue(probe.finished)
        XCTAssertFalse(probe.wroteOnMain)
        XCTAssertGreaterThan(probe.writeCount, 0)
    }

    func testExistingHistoryJSONStillLoads() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = """
        {
          "records" : [
            {
              "byteCount" : 4,
              "copiedAt" : 1700000000000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
              "kind" : "text",
              "sourceApp" : "메모",
              "text" : "이전"
            }
          ]
        }
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("history.json"))
        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(store.records.map(\.text), ["이전"])
        XCTAssertEqual(store.records.first?.pinned, false)
    }
}

private final class HistoryWriteProbe {
    private struct State: Sendable {
        var writeCount = 0
        var wroteOnMain = false
        var finished = false
        var blockedOnce = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let blockFirstWrite: Bool
    private let delay: TimeInterval
    let entered = DispatchSemaphore(value: 0)
    private let proceed = DispatchSemaphore(value: 0)

    init(blockFirstWrite: Bool = false, delay: TimeInterval = 0) {
        self.blockFirstWrite = blockFirstWrite
        self.delay = delay
    }

    var writeCount: Int { state.withLock { $0.writeCount } }
    var wroteOnMain: Bool { state.withLock { $0.wroteOnMain } }
    var finished: Bool { state.withLock { $0.finished } }

    func write(_ data: Data, to url: URL) throws {
        let shouldBlock = state.withLock { state -> Bool in
            state.writeCount += 1
            if Thread.isMainThread {
                state.wroteOnMain = true
            }
            if blockFirstWrite && !state.blockedOnce {
                state.blockedOnce = true
                return true
            }
            return false
        }
        if shouldBlock {
            entered.signal()
            proceed.wait()
        }
        if delay > 0 {
            Thread.sleep(forTimeInterval: delay)
        }
        try data.write(to: url, options: .atomic)
        state.withLock { $0.finished = true }
    }

    func resetFinished() {
        state.withLock { $0.finished = false }
    }

    func release() {
        proceed.signal()
    }
}
