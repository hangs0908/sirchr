import XCTest
@testable import SirchrCore

final class ClipboardHistoryTests: XCTestCase {
    private static let onePixelPNG =
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-tests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func testNewestFirstAndCapacityDropsOldest() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        for index in 0..<51 {
            _ = try store.addText(
                "item-\(index)",
                sourceApp: "메모",
                at: base.addingTimeInterval(TimeInterval(index))
            )
        }
        XCTAssertEqual(store.records.count, ClipboardHistoryStore.capacity)
        XCTAssertEqual(store.records.first?.text, "item-50")
        XCTAssertEqual(store.records.last?.text, "item-1")
        XCTAssertFalse(store.records.contains { $0.text == "item-0" })
    }

    func testTextDedupeMovesExistingItemToFrontAndKeepsIdentity() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let first = try store.addText("알파", sourceApp: "메모", at: base)
        _ = try store.addText("베타", sourceApp: "메모", at: base.addingTimeInterval(10))
        let again = try store.addText("알파", sourceApp: "Safari", at: base.addingTimeInterval(20))

        XCTAssertEqual(store.records.map(\.text), ["알파", "베타"])
        XCTAssertEqual(again.id, first.id)
        XCTAssertEqual(store.records[0].sourceApp, "Safari")
        XCTAssertEqual(store.records[0].copiedAt, base.addingTimeInterval(20))
    }

    func testDedupeAtCapacityDoesNotDropOtherItems() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        for index in 0..<50 {
            _ = try store.addText("item-\(index)", sourceApp: nil, at: base.addingTimeInterval(TimeInterval(index)))
        }
        _ = try store.addText("item-0", sourceApp: "메모", at: base.addingTimeInterval(100))
        XCTAssertEqual(store.records.count, 50)
        XCTAssertEqual(store.records.first?.text, "item-0")
        XCTAssertEqual(store.records.filter { $0.text == "item-0" }.count, 1)
        XCTAssertTrue(store.records.contains { $0.text == "item-49" })
    }

    func testImageDedupeUsesBytesAndPersistsAcrossLaunch() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let bytes = Data([9, 8, 7, 6, 5, 4])
        let first = try store.addImage(
            ImagePayload(data: bytes, width: 4, height: 2, label: "스크린샷"),
            sourceApp: "미리보기",
            at: base
        )
        let same = try store.addImage(
            ImagePayload(data: bytes, width: 8, height: 8, label: "다시"),
            sourceApp: "Safari",
            at: base.addingTimeInterval(30)
        )
        let other = try store.addImage(
            ImagePayload(data: Data([1, 2, 3]), width: 1, height: 1, label: "다른 이미지"),
            sourceApp: nil,
            at: base.addingTimeInterval(40)
        )

        XCTAssertEqual(same.id, first.id)
        XCTAssertEqual(store.records.map(\.id), [other.id, first.id])
        XCTAssertEqual(store.records[1].text, "다시")
        XCTAssertEqual(store.records[1].width, 4)
        let files = try FileManager.default.contentsOfDirectory(
            at: directory.appendingPathComponent("images"),
            includingPropertiesForKeys: nil
        )
        XCTAssertEqual(files.count, 2)

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records, store.records)
        let url = try XCTUnwrap(reloaded.imageURL(for: reloaded.records[1]))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testEvictingAnImageDeletesItsFile() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let image = try store.addImage(
            ImagePayload(data: Data([4, 5, 6]), width: 2, height: 2, label: "오래된 이미지"),
            sourceApp: nil,
            at: base
        )
        let imageURL = try XCTUnwrap(store.imageURL(for: image))
        XCTAssertTrue(FileManager.default.fileExists(atPath: imageURL.path))
        for index in 0..<50 {
            _ = try store.addText("item-\(index)", sourceApp: nil, at: base.addingTimeInterval(TimeInterval(index + 1)))
        }
        XCTAssertEqual(store.records.count, 50)
        XCTAssertFalse(store.records.contains { $0.id == image.id })
        XCTAssertFalse(FileManager.default.fileExists(atPath: imageURL.path))
    }

    func testDeletePersistsAndRemovesImageBytes() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let date = Date(timeIntervalSince1970: 1_700_000_100)
        let image = try store.addImage(
            ImagePayload(data: Data([1, 1, 1]), width: nil, height: nil, label: "이미지"),
            sourceApp: nil,
            at: date
        )
        _ = try store.addText("남길 글", sourceApp: "메모", at: date.addingTimeInterval(5))
        let url = try XCTUnwrap(store.imageURL(for: image))
        try store.remove(id: image.id)

        XCTAssertEqual(store.records.map(\.text), ["남길 글"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.map(\.text), ["남길 글"])
    }

    func testEmptyImageIsRejectedAndCorruptFileLoadsEmpty() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertThrowsError(
            try store.addImage(ImagePayload(data: Data(), width: nil, height: nil, label: nil), sourceApp: nil)
        )
        try Data("not json".utf8).write(to: directory.appendingPathComponent("history.json"))
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertTrue(reloaded.records.isEmpty)
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("history.json").path)
        )
        XCTAssertEqual(
            try String(contentsOf: directory.appendingPathComponent("history.json.unreadable"), encoding: .utf8),
            "not json"
        )
    }

    func testUnreadableHistoryIsPreservedAndLaterSavesDoNotOverwriteIt() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        _ = try store.addText("이전 기록", sourceApp: "메모")
        let index = directory.appendingPathComponent("history.json")
        try Data("not json".utf8).write(to: index)

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertTrue(reloaded.records.isEmpty)
        _ = try reloaded.addText("새 기록", sourceApp: "메모")

        XCTAssertEqual(reloaded.records.map(\.text), ["새 기록"])
        XCTAssertEqual(
            try String(contentsOf: directory.appendingPathComponent("history.json.unreadable"), encoding: .utf8),
            "not json"
        )
        let saved = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(saved.records.map(\.text), ["새 기록"])
        XCTAssertEqual(
            try String(contentsOf: directory.appendingPathComponent("history.json.unreadable"), encoding: .utf8),
            "not json"
        )
    }

    func testStoredBinFileStillLoadsAsPNG() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let png = try XCTUnwrap(Data(base64Encoded: Self.onePixelPNG))
        let record = try store.addImage(
            ImagePayload(data: png, width: 1, height: 1, label: "픽셀"),
            sourceApp: nil
        )
        let url = try XCTUnwrap(store.imageURL(for: record))
        XCTAssertEqual(url.pathExtension, "bin")
        let stored = try XCTUnwrap(StoredImageFile.read(at: url))
        XCTAssertEqual(stored.width, 1)
        XCTAssertEqual(stored.height, 1)
        XCTAssertEqual(stored.data, png)
        XCTAssertNil(StoredImageFile.read(Data([1, 2, 3, 4])))
    }

    func testTextAndImageBothReloadInOrder() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let date = Date(timeIntervalSince1970: 1_700_000_200)
        _ = try store.addText("먼저", sourceApp: "메모", at: date)
        _ = try store.addImage(
            ImagePayload(data: Data([7, 7]), width: 10, height: 12, label: "그림"),
            sourceApp: "미리보기",
            at: date.addingTimeInterval(3)
        )
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.map(\.kind), [.image, .text])
        XCTAssertEqual(reloaded.records.map(\.text), ["그림", "먼저"])
        XCTAssertEqual(reloaded.records[0].width, 10)
        XCTAssertEqual(reloaded.records[0].height, 12)
    }
}
