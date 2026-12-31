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

        store.flush()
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
        store.flush()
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
        store.flush()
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
        store.flush()
        let index = directory.appendingPathComponent("history.json")
        try Data("not json".utf8).write(to: index)

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertTrue(reloaded.records.isEmpty)
        _ = try reloaded.addText("새 기록", sourceApp: "메모")
        reloaded.flush()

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
        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.map(\.kind), [.image, .text])
        XCTAssertEqual(reloaded.records.map(\.text), ["그림", "먼저"])
        XCTAssertEqual(reloaded.records[0].width, 10)
        XCTAssertEqual(reloaded.records[0].height, 12)
        XCTAssertFalse(reloaded.records.contains(where: \.pinned))
    }

    func testLegacyPinnedHistoryUsesCopiedAtAsPinnedAt() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = """
        {
          "records" : [
            {
              "byteCount" : 6,
              "copiedAt" : 1700000002000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE1",
              "kind" : "text",
              "pinned" : true,
              "sourceApp" : "메모",
              "text" : "먼저 고정"
            },
            {
              "byteCount" : 8,
              "copiedAt" : 1700000001000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE2",
              "kind" : "text",
              "pinned" : true,
              "sourceApp" : "메모",
              "text" : "나중 복사"
            },
            {
              "byteCount" : 4,
              "copiedAt" : 1700000003000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE3",
              "kind" : "text",
              "sourceApp" : "메모",
              "text" : "일반"
            }
          ]
        }
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("history.json"))
        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(store.records.map(\.text), ["먼저 고정", "나중 복사", "일반"])
        XCTAssertEqual(store.records[0].pinnedAt, Date(timeIntervalSince1970: 1_700_000_002))
        XCTAssertEqual(store.records[1].pinnedAt, Date(timeIntervalSince1970: 1_700_000_001))
        XCTAssertNil(store.records[2].pinnedAt)
        XCTAssertEqual(
            ClipboardListOrder.ordered(store.records).map(\.text),
            ["먼저 고정", "나중 복사", "일반"]
        )
    }

    func testPinStoresPinnedAtAndUnpinClearsIt() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let first = try store.addText("알파", sourceApp: "메모", at: base)
        let second = try store.addText("베타", sourceApp: "메모", at: base.addingTimeInterval(10))
        try store.setPinned(true, id: first.id, at: base.addingTimeInterval(20))
        try store.setPinned(true, id: second.id, at: base.addingTimeInterval(30))

        XCTAssertEqual(store.records.first { $0.id == first.id }?.pinnedAt, base.addingTimeInterval(20))
        XCTAssertEqual(store.records.first { $0.id == second.id }?.pinnedAt, base.addingTimeInterval(30))
        XCTAssertEqual(
            ClipboardListOrder.ordered(store.records).map(\.text),
            ["베타", "알파"]
        )

        try store.setPinned(false, id: first.id)
        XCTAssertEqual(store.records.first { $0.id == first.id }?.pinned, false)
        XCTAssertNil(store.records.first { $0.id == first.id }?.pinnedAt)
        XCTAssertEqual(
            ClipboardListOrder.ordered(store.records).map(\.text),
            ["베타", "알파"]
        )

        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.first { $0.id == second.id }?.pinnedAt, base.addingTimeInterval(30))
        XCTAssertNil(reloaded.records.first { $0.id == first.id }?.pinnedAt)
    }

    func testPinnedAtSurvivesSaveAndReloadBitExactly() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let copiedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let record = try store.addText("고정 왕복", sourceApp: "메모", at: copiedAt)
        try store.setPinned(true, id: record.id)
        let before = store.records
        XCTAssertNotNil(before.first?.pinnedAt)

        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records, before)
    }

    func testLegacyHistoryWithoutPinnedLoadsAsUnpinned() throws {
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

    func testPinnedItemSurvivesCapacityEvictionAndRelaunch() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let pinned = try store.addText("고정할 항목", sourceApp: "메모", at: base)
        try store.setPinned(true, id: pinned.id)
        for index in 0..<51 {
            _ = try store.addText(
                "item-\(index)",
                sourceApp: nil,
                at: base.addingTimeInterval(TimeInterval(index + 1))
            )
        }
        XCTAssertEqual(store.records.filter { !$0.pinned }.count, ClipboardHistoryStore.capacity)
        XCTAssertTrue(store.records.contains { $0.id == pinned.id && $0.pinned })
        XCTAssertEqual(store.records.last?.id, pinned.id)
        XCTAssertFalse(store.records.contains { $0.text == "item-0" })
        XCTAssertTrue(store.records.contains { $0.text == "item-1" })

        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertTrue(reloaded.records.contains { $0.id == pinned.id && $0.pinned })
        XCTAssertEqual(reloaded.records.filter { !$0.pinned }.count, ClipboardHistoryStore.capacity)
    }

    func testPinnedImageSurvivesEvictionAndKeepsItsFile() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let image = try store.addImage(
            ImagePayload(data: Data([4, 5, 6]), width: 2, height: 2, label: "고정 이미지"),
            sourceApp: nil,
            at: base
        )
        try store.setPinned(true, id: image.id)
        let imageURL = try XCTUnwrap(store.imageURL(for: image))
        for index in 0..<51 {
            _ = try store.addText("item-\(index)", sourceApp: nil, at: base.addingTimeInterval(TimeInterval(index + 1)))
        }
        XCTAssertTrue(store.records.contains { $0.id == image.id && $0.pinned })
        store.flush()
        XCTAssertTrue(FileManager.default.fileExists(atPath: imageURL.path))
    }

    func testRemoveDeletesAPinnedItem() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let record = try store.addText("고정 삭제", sourceApp: "메모")
        try store.setPinned(true, id: record.id)
        try store.remove(id: record.id)
        XCTAssertTrue(store.records.isEmpty)
        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertTrue(reloaded.records.isEmpty)
    }

    func testClearUnpinnedKeepsPinnedRecordsAndDeletesClearedImages() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let date = Date(timeIntervalSince1970: 1_700_000_300)
        let pinnedText = try store.addText("남을 글", sourceApp: "메모", at: date)
        try store.setPinned(true, id: pinnedText.id)
        let pinnedImage = try store.addImage(
            ImagePayload(data: Data([2, 2, 2]), width: 1, height: 1, label: "남을 이미지"),
            sourceApp: nil,
            at: date.addingTimeInterval(1)
        )
        try store.setPinned(true, id: pinnedImage.id)
        let doomedImage = try store.addImage(
            ImagePayload(data: Data([3, 3, 3]), width: 1, height: 1, label: "지울 이미지"),
            sourceApp: nil,
            at: date.addingTimeInterval(2)
        )
        _ = try store.addText("지울 글", sourceApp: "메모", at: date.addingTimeInterval(3))
        let doomedURL = try XCTUnwrap(store.imageURL(for: doomedImage))
        let keptURL = try XCTUnwrap(store.imageURL(for: pinnedImage))

        try store.clearUnpinned()

        XCTAssertEqual(Set(store.records.map(\.id)), [pinnedText.id, pinnedImage.id])
        XCTAssertTrue(store.records.allSatisfy(\.pinned))
        XCTAssertFalse(store.hasUnpinnedRecords)
        store.flush()
        XCTAssertFalse(FileManager.default.fileExists(atPath: doomedURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keptURL.path))

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(Set(reloaded.records.map(\.id)), [pinnedText.id, pinnedImage.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: keptURL.path))
    }

    func testTogglePinPersistsAndPromoteKeepsThePin() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let first = try store.addText("알파", sourceApp: "메모")
        _ = try store.addText("베타", sourceApp: "메모")
        try store.togglePin(id: first.id)
        XCTAssertEqual(store.records.first { $0.id == first.id }?.pinned, true)
        let again = try store.addText("알파", sourceApp: "Safari")
        XCTAssertEqual(again.id, first.id)
        XCTAssertTrue(again.pinned)
        XCTAssertEqual(store.records.first?.id, first.id)

        try store.togglePin(id: first.id)
        XCTAssertEqual(store.records.first?.pinned, false)
        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.first?.pinned, false)
    }

    func testNewHistoryDirectoriesAndFilesAreOwnerOnly() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(try posixMode(directory), 0o700)
        XCTAssertEqual(try posixMode(directory.appendingPathComponent("images")), 0o700)

        _ = try store.addText("권한 글", sourceApp: "메모")
        store.flush()
        XCTAssertEqual(try posixMode(directory.appendingPathComponent("history.json")), 0o600)

        let image = try store.addImage(
            ImagePayload(data: Data([1, 2, 3, 4]), width: 1, height: 1, label: "권한 이미지"),
            sourceApp: nil
        )
        let imageURL = try XCTUnwrap(store.imageURL(for: image))
        XCTAssertEqual(try posixMode(imageURL), 0o600)
    }

    func testLaunchRepairsHistoryPermissionsWithoutChangingRecords() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let pinned = try store.addText("고정 유지", sourceApp: "메모", at: base)
        try store.setPinned(true, id: pinned.id)
        let image = try store.addImage(
            ImagePayload(data: Data([9, 9, 9]), width: 2, height: 2, label: "남을 이미지"),
            sourceApp: nil,
            at: base.addingTimeInterval(1)
        )
        try store.setPinned(true, id: image.id)
        store.flush()
        let imageURL = try XCTUnwrap(store.imageURL(for: image))
        let before = store.records

        try setPOSIXMode(0o755, at: directory)
        try setPOSIXMode(0o755, at: directory.appendingPathComponent("images"))
        try setPOSIXMode(0o644, at: directory.appendingPathComponent("history.json"))
        try setPOSIXMode(0o644, at: imageURL)
        let unreadable = directory.appendingPathComponent("history.json.unreadable")
        try Data("broken".utf8).write(to: unreadable)
        try setPOSIXMode(0o644, at: unreadable)
        let unreadableNumbered = directory.appendingPathComponent("history.json.unreadable-2")
        try Data("broken-2".utf8).write(to: unreadableNumbered)
        try setPOSIXMode(0o644, at: unreadableNumbered)

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records, before)
        XCTAssertEqual(reloaded.records.map(\.pinned), [true, true])
        XCTAssertEqual(try Data(contentsOf: imageURL), Data([9, 9, 9]))
        XCTAssertEqual(try posixMode(directory), 0o700)
        XCTAssertEqual(try posixMode(directory.appendingPathComponent("images")), 0o700)
        XCTAssertEqual(try posixMode(directory.appendingPathComponent("history.json")), 0o600)
        XCTAssertEqual(try posixMode(imageURL), 0o600)
        XCTAssertEqual(try posixMode(unreadable), 0o600)
        XCTAssertEqual(try posixMode(unreadableNumbered), 0o600)
        XCTAssertEqual(try String(contentsOf: unreadable, encoding: .utf8), "broken")
    }

    func testCorruptHistoryRepairKeepsUnreadableFileOwnerOnly() throws {
        _ = try ClipboardHistoryStore(directory: directory)
        try Data("not json".utf8).write(to: directory.appendingPathComponent("history.json"))
        try setPOSIXMode(0o644, at: directory.appendingPathComponent("history.json"))

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertTrue(reloaded.records.isEmpty)
        let unreadable = directory.appendingPathComponent("history.json.unreadable")
        XCTAssertEqual(try String(contentsOf: unreadable, encoding: .utf8), "not json")
        XCTAssertEqual(try posixMode(unreadable), 0o600)
        XCTAssertEqual(try posixMode(directory), 0o700)
    }

    func testValidImageFileStillLoadsCopiesAndDeletes() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let bytes = Data([5, 4, 3, 2, 1])
        let image = try store.addImage(
            ImagePayload(data: bytes, width: 3, height: 3, label: "정상 이미지"),
            sourceApp: nil
        )
        XCTAssertEqual(image.imageFile, "\(image.id.uuidString).bin")
        let url = try XCTUnwrap(store.imageURL(for: image))
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "images")
        XCTAssertEqual(try Data(contentsOf: url), bytes)

        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        let loaded = try XCTUnwrap(reloaded.records.first)
        let loadedURL = try XCTUnwrap(reloaded.imageURL(for: loaded))
        XCTAssertEqual(try Data(contentsOf: loadedURL), bytes)

        try reloaded.remove(id: loaded.id)
        reloaded.flush()
        XCTAssertFalse(FileManager.default.fileExists(atPath: loadedURL.path))
        XCTAssertTrue(reloaded.records.isEmpty)
    }

    func testInvalidImageFileIsNotReadDeletedOrCopied() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let images = directory.appendingPathComponent("images", isDirectory: true)
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)

        let outside = directory.appendingPathComponent("outside-secret.bin")
        try Data("outside-secret".utf8).write(to: outside)
        let nested = images.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let nestedFile = nested.appendingPathComponent("secret.bin")
        try Data("nested-secret".utf8).write(to: nestedFile)
        let absolute = directory.appendingPathComponent("absolute-secret.bin")
        try Data("absolute-secret".utf8).write(to: absolute)

        let validID = UUID()
        let validName = "\(validID.uuidString).bin"
        let validBytes = Data([8, 8, 8])
        try validBytes.write(to: images.appendingPathComponent(validName))

        let traversalID = UUID()
        let absoluteID = UUID()
        let nestedID = UUID()
        let plainID = UUID()
        let json = """
        {
          "records" : [
            {
              "byteCount" : 3,
              "copiedAt" : 1700000004000,
              "id" : "\(validID.uuidString)",
              "imageFile" : "\(validName)",
              "imageHash" : "valid",
              "kind" : "image",
              "pinned" : true,
              "text" : "정상"
            },
            {
              "byteCount" : 4,
              "copiedAt" : 1700000003000,
              "id" : "\(traversalID.uuidString)",
              "imageFile" : "../outside-secret.bin",
              "imageHash" : "bad-traversal",
              "kind" : "image",
              "pinned" : true,
              "text" : "상위경로"
            },
            {
              "byteCount" : 4,
              "copiedAt" : 1700000002000,
              "id" : "\(absoluteID.uuidString)",
              "imageFile" : "\(absolute.path)",
              "imageHash" : "bad-absolute",
              "kind" : "image",
              "pinned" : false,
              "text" : "절대경로"
            },
            {
              "byteCount" : 4,
              "copiedAt" : 1700000001000,
              "id" : "\(nestedID.uuidString)",
              "imageFile" : "nested/secret.bin",
              "imageHash" : "bad-nested",
              "kind" : "image",
              "pinned" : false,
              "text" : "중첩경로"
            },
            {
              "byteCount" : 4,
              "copiedAt" : 1700000000000,
              "id" : "\(plainID.uuidString)",
              "imageFile" : "abc.bin",
              "imageHash" : "bad-name",
              "kind" : "image",
              "pinned" : false,
              "text" : "잘못된이름"
            }
          ]
        }
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("history.json"))

        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(store.records.count, 5)
        XCTAssertEqual(store.records.filter(\.pinned).count, 2)

        let valid = try XCTUnwrap(store.records.first { $0.id == validID })
        let validURL = try XCTUnwrap(store.imageURL(for: valid))
        XCTAssertEqual(try Data(contentsOf: validURL), validBytes)

        for id in [traversalID, absoluteID, nestedID, plainID] {
            let record = try XCTUnwrap(store.records.first { $0.id == id })
            XCTAssertNil(store.imageURL(for: record))
        }

        try store.remove(id: traversalID)
        try store.remove(id: absoluteID)
        try store.remove(id: nestedID)
        try store.remove(id: plainID)

        XCTAssertEqual(try Data(contentsOf: outside), Data("outside-secret".utf8))
        XCTAssertEqual(try Data(contentsOf: nestedFile), Data("nested-secret".utf8))
        XCTAssertEqual(try Data(contentsOf: absolute), Data("absolute-secret".utf8))
        XCTAssertEqual(store.records.map(\.id), [validID])
        XCTAssertEqual(try Data(contentsOf: validURL), validBytes)

        try store.remove(id: validID)
        store.flush()
        XCTAssertFalse(FileManager.default.fileExists(atPath: validURL.path))
    }

    func testWriteImageRejectsUnsafeIdentifiersAndCannotTargetHistoryJSON() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        _ = store
        let images = HistoryStorage.imagesDirectory(in: directory)
        let id = UUID()
        try HistoryStorage.writeImage(Data([1, 2, 3]), id: id.uuidString, baseDirectory: directory)
        let written = images.appendingPathComponent("\(id.uuidString).bin")
        XCTAssertEqual(try Data(contentsOf: written), Data([1, 2, 3]))
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("\(id.uuidString).bin").path)
        )

        let history = directory.appendingPathComponent("history.json")
        let before = FileManager.default.fileExists(atPath: history.path)
            ? try Data(contentsOf: history)
            : nil
        for bad in ["../history", "..", "nested/id", "/tmp/history.json", "history.json", "\(id.uuidString)/../history.json"] {
            XCTAssertThrowsError(
                try HistoryStorage.writeImage(Data("nope".utf8), id: bad, baseDirectory: directory)
            ) { error in
                XCTAssertEqual(error as? HistoryStorage.WriteError, .invalidImageIdentifier)
            }
        }
        if let before {
            XCTAssertEqual(try Data(contentsOf: history), before)
        } else {
            XCTAssertFalse(FileManager.default.fileExists(atPath: history.path))
        }
        XCTAssertFalse(HistoryStorage.isSafeImageIdentifier("../history"))
        XCTAssertFalse(HistoryStorage.isSafeImageIdentifier("a/b"))
        XCTAssertTrue(HistoryStorage.isSafeImageIdentifier(id.uuidString))
    }

    func testStoredImageFileNameRejectsPathsAndAcceptsUUIDBin() {
        let id = UUID()
        XCTAssertTrue(HistoryStorage.isStoredImageFileName("\(id.uuidString).bin"))
        XCTAssertTrue(HistoryStorage.isStoredImageFileName("\(id.uuidString.lowercased()).bin"))
        XCTAssertFalse(HistoryStorage.isStoredImageFileName("../\(id.uuidString).bin"))
        XCTAssertFalse(HistoryStorage.isStoredImageFileName("/tmp/\(id.uuidString).bin"))
        XCTAssertFalse(HistoryStorage.isStoredImageFileName("nested/\(id.uuidString).bin"))
        XCTAssertFalse(HistoryStorage.isStoredImageFileName("abc.bin"))
        XCTAssertFalse(HistoryStorage.isStoredImageFileName("\(id.uuidString).png"))
        XCTAssertFalse(HistoryStorage.isStoredImageFileName(id.uuidString))
    }

    private func posixMode(_ url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let value = try XCTUnwrap(attributes[.posixPermissions] as? NSNumber)
        return value.intValue & 0o777
    }

    private func setPOSIXMode(_ mode: Int, at url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }
}
