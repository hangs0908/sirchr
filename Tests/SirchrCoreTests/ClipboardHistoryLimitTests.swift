import XCTest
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
