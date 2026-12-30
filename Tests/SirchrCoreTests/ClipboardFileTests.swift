import XCTest
@testable import SirchrCore

#if canImport(AppKit)
import AppKit
#endif

final class ClipboardFileTests: XCTestCase {
    private static let onePixelPNG =
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    private var directory: URL!
    private var filesDirectory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-file-tests-\(UUID().uuidString)", isDirectory: true)
        filesDirectory = directory.appendingPathComponent("files", isDirectory: true)
        try FileManager.default.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func testFileURLStringsBecomeFilePaths() {
        let paths = FileClipboard.paths(
            fileURLStrings: ["file:///tmp/notes.txt", "file:///tmp/photo.png"],
            filenames: ["/ignored/old.txt"]
        )
        XCTAssertEqual(paths, ["/tmp/notes.txt", "/tmp/photo.png"])
        XCTAssertTrue(FileClipboard.prefersFiles(filePaths: paths))
    }

    func testFilenamesPasteboardTypeIsUsedWhenFileURLIsMissing() {
        let paths = FileClipboard.paths(fileURLStrings: [], filenames: ["/tmp/report.pdf"])
        XCTAssertEqual(paths, ["/tmp/report.pdf"])
    }

    func testPNGNamedFileIsAFileItemEvenWhenAnIconImageIsPresent() throws {
        let png = filesDirectory.appendingPathComponent("photo.png")
        try XCTUnwrap(Data(base64Encoded: Self.onePixelPNG)).write(to: png)
        let paths = FileClipboard.paths(
            fileURLStrings: [png.absoluteString],
            filenames: [png.path]
        )
        XCTAssertEqual(paths, [png.standardizedFileURL.path])
        XCTAssertTrue(FileClipboard.prefersFiles(filePaths: paths))
        XCTAssertTrue(FileClipboard.isImageFile(png.path))
        XCTAssertEqual(FileClipboard.displayTitle(for: paths), "photo.png")
    }

    #if canImport(AppKit)
    func testPasteboardFileURLCapturePrefersFilesOverPNGNameAndIcon() throws {
        let png = filesDirectory.appendingPathComponent("shot.png")
        try XCTUnwrap(Data(base64Encoded: Self.onePixelPNG)).write(to: png)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("sirchr-file-capture-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.writeObjects([png as NSURL])
        pasteboard.setString("shot.png", forType: .string)
        pasteboard.setPropertyList([png.path], forType: NSPasteboard.PasteboardType(FileClipboard.filenamesPasteboardType))
        if let icon = NSWorkspace.shared.icon(forFile: png.path).tiffRepresentation {
            pasteboard.setData(icon, forType: .tiff)
        }

        let paths = FileClipboard.paths(from: pasteboard)
        XCTAssertEqual(paths, [png.standardizedFileURL.path])
        XCTAssertTrue(FileClipboard.prefersFiles(filePaths: paths))
        XCTAssertEqual(pasteboard.string(forType: .string), "shot.png")
        XCTAssertNotNil(pasteboard.data(forType: .tiff))
    }

    func testPasteboardWithoutFileURLIsNotAFileCapture() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("sirchr-text-capture-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("그냥 글", forType: .string)
        XCTAssertTrue(FileClipboard.paths(from: pasteboard).isEmpty)
        XCTAssertFalse(FileClipboard.prefersFiles(filePaths: FileClipboard.paths(from: pasteboard)))
    }

    func testPasteboardFilenamesOnlyWithoutFileURLBecomesFilePaths() throws {
        let file = filesDirectory.appendingPathComponent("only-names.txt")
        try Data("names".utf8).write(to: file)
        let filenamesType = NSPasteboard.PasteboardType(FileClipboard.filenamesPasteboardType)
        let fileURLType = NSPasteboard.PasteboardType(FileClipboard.fileURLPasteboardType)

        // NSPasteboard.setPropertyList(NSFilenamesPboardType) synthesizes public.file-url.
        // Write only the legacy filenames flavor so the fallback is the sole source of paths.
        let scratch = NSPasteboard(name: NSPasteboard.Name("sirchr-filenames-scratch-\(UUID().uuidString)"))
        scratch.clearContents()
        XCTAssertTrue(scratch.setPropertyList([file.path], forType: filenamesType))
        let namesData = try XCTUnwrap(scratch.data(forType: filenamesType))
        let dynType = try XCTUnwrap(
            (scratch.types ?? []).first { type in
                type.rawValue.hasPrefix("dyn.") && scratch.data(forType: type) == namesData
            }
        )

        let item = NSPasteboardItem()
        XCTAssertTrue(item.setData(namesData, forType: dynType))
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("sirchr-filenames-only-\(UUID().uuidString)"))
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([item]))
        XCTAssertNil(pasteboard.string(forType: fileURLType))
        XCTAssertNil(pasteboard.data(forType: fileURLType))
        XCTAssertFalse((pasteboard.types ?? []).contains(fileURLType))
        XCTAssertTrue((pasteboard.types ?? []).contains(filenamesType))
        XCTAssertEqual(pasteboard.propertyList(forType: filenamesType) as? [String], [file.path])
        XCTAssertTrue((pasteboard.pasteboardItems ?? []).allSatisfy { $0.string(forType: fileURLType) == nil })

        let paths = FileClipboard.paths(from: pasteboard)
        XCTAssertEqual(paths, [file.standardizedFileURL.path])
        XCTAssertTrue(FileClipboard.prefersFiles(filePaths: paths))
    }
    #endif

    func testSavingFileRecordsReloadsPathsAndTitle() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let note = filesDirectory.appendingPathComponent("메모.txt")
        let png = filesDirectory.appendingPathComponent("사진.png")
        try Data("hello".utf8).write(to: note)
        try XCTUnwrap(Data(base64Encoded: Self.onePixelPNG)).write(to: png)
        let date = Date(timeIntervalSince1970: 1_700_000_400)
        let record = try store.addFiles(
            [note.path, png.path],
            sourceApp: "Finder",
            at: date,
            sourceBundleID: "com.apple.finder"
        )

        XCTAssertEqual(record.kind, .file)
        XCTAssertEqual(record.filePaths, [note.standardizedFileURL.path, png.standardizedFileURL.path])
        XCTAssertEqual(record.sourceApp, "Finder")
        XCTAssertEqual(record.sourceBundleID, "com.apple.finder")
        XCTAssertEqual(record.text, "메모.txt, 사진.png")
        XCTAssertEqual(ClipboardPresentation.kindLabel(for: record), "파일")

        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records, store.records)
        XCTAssertEqual(reloaded.records.first?.kind, .file)
        XCTAssertEqual(reloaded.records.first?.filePaths, record.filePaths)
    }

    func testLegacyHistoryWithoutFileFieldsStillLoads() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = """
        {
          "records" : [
            {
              "byteCount" : 4,
              "copiedAt" : 1700000000000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE1",
              "kind" : "text",
              "sourceApp" : "메모",
              "text" : "이전 글"
            },
            {
              "byteCount" : 12,
              "copiedAt" : 1700000001000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE2",
              "imageFile" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE2.bin",
              "imageHash" : "abc",
              "kind" : "image",
              "text" : "이전 이미지"
            }
          ]
        }
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("history.json"))
        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(store.records.map(\.kind), [.text, .image])
        XCTAssertEqual(store.records.map(\.text), ["이전 글", "이전 이미지"])
        XCTAssertNil(store.records[0].filePaths)
        XCTAssertNil(store.records[1].filePaths)
        XCTAssertEqual(store.records[1].pinned, false)
    }

    func testTypedSearchMatchesFileNamesAndStillSkipsImages() throws {
        let file = ClipboardRecord(
            id: UUID(),
            kind: .file,
            text: "회의록.pdf",
            imageHash: nil,
            imageFile: nil,
            byteCount: 1,
            width: nil,
            height: nil,
            sourceApp: "Finder",
            copiedAt: Date(timeIntervalSince1970: 1_700_000_500),
            filePaths: ["/tmp/회의록.pdf"]
        )
        let image = ClipboardRecord(
            id: UUID(),
            kind: .image,
            text: "회의록 스크린샷",
            imageHash: "abc",
            imageFile: "abc.bin",
            byteCount: 12,
            width: 10,
            height: 10,
            sourceApp: "미리보기",
            copiedAt: Date(timeIntervalSince1970: 1_700_000_400)
        )
        let result = SearchEngine.search(
            query: "회의록",
            scope: .clipboard,
            clipboard: [file, image],
            apps: [],
            settings: []
        )
        XCTAssertEqual(result.hits.map(\.title), ["회의록.pdf"])
        XCTAssertEqual(SearchHit.clipboard(file).title, "회의록.pdf")
    }

    func testMissingOriginalFilesAreReportedAndExistingOnesRemain() throws {
        let kept = filesDirectory.appendingPathComponent("남음.txt")
        try Data("ok".utf8).write(to: kept)
        let gone = filesDirectory.appendingPathComponent("사라짐.txt").path
        XCTAssertEqual(FileClipboard.existingPaths([kept.path, gone]), [kept.standardizedFileURL.path])
        XCTAssertEqual(FileClipboard.missingCount([kept.path, gone]), 1)
        XCTAssertEqual(FileClipboard.existingPaths([gone]), [])
    }

    func testUnknownKindIsSkippedAndHistoryStaysReadable() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = """
        {
          "records" : [
            {
              "byteCount" : 4,
              "copiedAt" : 1700000002000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE1",
              "kind" : "text",
              "sourceApp" : "메모",
              "text" : "남는 글"
            },
            {
              "copiedAt" : 1700000001000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEE9",
              "kind" : "bookmark",
              "text" : "나중 종류"
            }
          ]
        }
        """
        let index = directory.appendingPathComponent("history.json")
        try Data(json.utf8).write(to: index)
        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(store.records.filter { !$0.kind.isUnknown }.map(\.text), ["남는 글"])
        XCTAssertEqual(store.records.filter(\.kind.isUnknown).count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: index.path))
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("history.json.unreadable").path)
        )
        let recent = SearchEngine.search(
            query: "",
            scope: .clipboard,
            clipboard: store.records,
            apps: [],
            settings: []
        )
        XCTAssertEqual(recent.hits.map(\.title), ["남는 글"])

        _ = try store.addText("새 글", sourceApp: "메모")
        store.flush()
        let saved = try String(contentsOf: index, encoding: .utf8)
        XCTAssertTrue(saved.contains("bookmark"))
        XCTAssertTrue(saved.contains("나중 종류"))
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("history.json.unreadable").path)
        )

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.filter { !$0.kind.isUnknown }.map(\.text), ["새 글", "남는 글"])
        XCTAssertEqual(reloaded.records.filter(\.kind.isUnknown).count, 1)
        XCTAssertTrue(try String(contentsOf: index, encoding: .utf8).contains("bookmark"))
    }

    func testClearUnpinnedRemovesUnpinnedUnknownAndKeepsPinnedUnknown() throws {
        try writeMixedUnknownHistory()
        let store = try ClipboardHistoryStore(directory: directory)
        try store.clearUnpinned()
        store.flush()

        let saved = try String(contentsOf: directory.appendingPathComponent("history.json"), encoding: .utf8)
        XCTAssertFalse(saved.contains("미고정 비밀"))
        XCTAssertTrue(saved.contains("고정 비밀"))
        XCTAssertEqual(store.records.filter(\.kind.isUnknown).map(\.pinned), [true])
        XCTAssertTrue(store.records.allSatisfy(\.pinned))

        let reloaded = try ClipboardHistoryStore(directory: directory)
        let disk = try String(contentsOf: directory.appendingPathComponent("history.json"), encoding: .utf8)
        XCTAssertFalse(disk.contains("미고정 비밀"))
        XCTAssertTrue(disk.contains("고정 비밀"))
        XCTAssertEqual(reloaded.records.filter(\.kind.isUnknown).count, 1)
        XCTAssertEqual(reloaded.records.filter(\.kind.isUnknown).first?.pinned, true)
    }

    func testUnknownRecordsCountTowardTheUnpinnedCapacity() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var items: [String] = [
            """
            {
              "copiedAt" : 1700000100000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE01",
              "kind" : "futureThing",
              "text" : "새 unknown"
            }
            """,
            """
            {
              "copiedAt" : 1700000090000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE02",
              "kind" : "futureThing",
              "text" : "다음 unknown"
            }
            """
        ]
        for index in (0..<49).reversed() {
            items.append(
                """
                {
                  "copiedAt" : \(1_700_000_000_000 + index),
                  "id" : "AAAAAAAA-BBBB-CCCC-DDDD-\(String(format: "%012d", index))",
                  "kind" : "text",
                  "text" : "글-\(index)"
                }
                """
            )
        }
        let json = "{ \"records\" : [\(items.joined(separator: ","))] }"
        try Data(json.utf8).write(to: directory.appendingPathComponent("history.json"))

        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(store.records.filter { !$0.pinned }.count, ClipboardHistoryStore.capacity)
        XCTAssertEqual(store.records.count, ClipboardHistoryStore.capacity)
        XCTAssertFalse(store.records.contains { $0.text == "글-0" })
        XCTAssertEqual(store.records.filter(\.kind.isUnknown).count, 2)

        _ = try store.addText("상한 넘김", sourceApp: "메모", at: Date(timeIntervalSince1970: 1_700_000_200))
        store.flush()
        XCTAssertEqual(store.records.filter { !$0.pinned }.count, ClipboardHistoryStore.capacity)
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.filter { !$0.pinned }.count, ClipboardHistoryStore.capacity)
        XCTAssertLessThanOrEqual(reloaded.records.count, ClipboardHistoryStore.capacity)
    }

    func testUnknownOriginalFieldsSurviveReloadWithoutDuplicates() throws {
        try writeMixedUnknownHistory()
        let store = try ClipboardHistoryStore(directory: directory)
        _ = try store.addText("저장 확인", sourceApp: "메모")
        store.flush()
        let first = try historyObjects()
        let unknown = first.filter { ($0["kind"] as? String) == "futureThing" }
        XCTAssertEqual(unknown.count, 2)
        XCTAssertEqual(Set(unknown.compactMap { $0["id"] as? String }).count, 2)
        XCTAssertTrue(unknown.contains { ($0["extra"] as? String) == "원본필드" && ($0["text"] as? String) == "미고정 비밀" })
        XCTAssertTrue(unknown.contains { ($0["extra"] as? String) == "고정필드" && ($0["text"] as? String) == "고정 비밀" })

        let reloaded = try ClipboardHistoryStore(directory: directory)
        _ = reloaded
        let second = try historyObjects()
        let again = second.filter { ($0["kind"] as? String) == "futureThing" }
        XCTAssertEqual(again.count, 2)
        XCTAssertEqual(Set(again.compactMap { $0["id"] as? String }).count, 2)
        XCTAssertTrue(again.contains { ($0["extra"] as? String) == "원본필드" })
        XCTAssertTrue(again.contains { ($0["extra"] as? String) == "고정필드" })
    }

    private func writeMixedUnknownHistory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = """
        {
          "records" : [
            {
              "copiedAt" : 1700000005000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE11",
              "kind" : "futureThing",
              "pinned" : false,
              "extra" : "원본필드",
              "text" : "미고정 비밀"
            },
            {
              "copiedAt" : 1700000004000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE12",
              "kind" : "futureThing",
              "pinned" : true,
              "pinnedAt" : 1700000004000,
              "extra" : "고정필드",
              "text" : "고정 비밀"
            },
            {
              "copiedAt" : 1700000003000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE13",
              "kind" : "text",
              "text" : "보통 글"
            },
            {
              "copiedAt" : 1700000002000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE14",
              "imageFile" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE14.bin",
              "imageHash" : "img",
              "kind" : "image",
              "text" : "그림"
            },
            {
              "copiedAt" : 1700000001000,
              "filePaths" : ["/tmp/mixed.txt"],
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE15",
              "kind" : "file",
              "text" : "mixed.txt"
            }
          ]
        }
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("history.json"))
    }

    private func historyObjects() throws -> [[String: Any]] {
        let data = try Data(contentsOf: directory.appendingPathComponent("history.json"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(root["records"] as? [[String: Any]])
    }

    func testUnknownMissingOrMistypedCommonFieldsAreDroppedAndNotRewritten() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = """
        {
          "records" : [
            {
              "copiedAt" : 1700000006000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE21",
              "kind" : "text",
              "text" : "남는 글"
            },
            {
              "copiedAt" : 1700000005000,
              "kind" : "futureThing",
              "text" : "아이디 없음"
            },
            {
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE22",
              "kind" : "futureThing",
              "text" : "시각 없음"
            },
            {
              "copiedAt" : 1700000004000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE23",
              "kind" : "futureThing",
              "pinned" : "yes",
              "text" : "고정 타입 오류"
            },
            {
              "copiedAt" : 1700000003000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE24",
              "kind" : "futureThing",
              "pinned" : true,
              "pinnedAt" : "soon",
              "text" : "고정시각 타입 오류"
            },
            {
              "copiedAt" : "yesterday",
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE25",
              "kind" : "futureThing",
              "text" : "시각 타입 오류"
            },
            {
              "copiedAt" : 1700000002000,
              "id" : 12,
              "kind" : "futureThing",
              "text" : "아이디 타입 오류"
            },
            {
              "copiedAt" : 1700000001000,
              "id" : "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEE26",
              "kind" : "futureThing",
              "text" : "정상 unknown"
            }
          ]
        }
        """
        let index = directory.appendingPathComponent("history.json")
        try Data(json.utf8).write(to: index)
        let store = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(store.records.filter { !$0.kind.isUnknown }.map(\.text), ["남는 글"])
        XCTAssertEqual(store.records.filter(\.kind.isUnknown).map(\.text), ["정상 unknown"])
        XCTAssertEqual(store.records.filter(\.kind.isUnknown).first?.pinned, false)
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("history.json.unreadable").path)
        )

        _ = try store.addText("저장 뒤", sourceApp: "메모")
        store.flush()
        let saved = try String(contentsOf: index, encoding: .utf8)
        XCTAssertTrue(saved.contains("정상 unknown"))
        XCTAssertTrue(saved.contains("남는 글"))
        for dropped in ["아이디 없음", "시각 없음", "고정 타입 오류", "고정시각 타입 오류", "시각 타입 오류", "아이디 타입 오류"] {
            XCTAssertFalse(saved.contains(dropped), dropped)
        }

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.filter(\.kind.isUnknown).map(\.text), ["정상 unknown"])
        XCTAssertFalse(reloaded.records.contains { $0.text == "아이디 없음" })
    }

    func testSameFileListIsDedupedAndPromoted() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let first = filesDirectory.appendingPathComponent("a.txt")
        try Data("a".utf8).write(to: first)
        let date = Date(timeIntervalSince1970: 1_700_000_600)
        let original = try store.addFiles([first.path], sourceApp: "Finder", at: date)
        _ = try store.addText("다른 글", sourceApp: "메모", at: date.addingTimeInterval(1))
        let again = try store.addFiles([first.path], sourceApp: "Finder", at: date.addingTimeInterval(2))
        XCTAssertEqual(again.id, original.id)
        XCTAssertEqual(store.records.first?.id, original.id)
        XCTAssertEqual(store.records.count, 2)
    }
}
