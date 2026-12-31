import XCTest
@testable import SirchrCore

final class ClipboardSourceTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-source-tests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func testSourceBundleIDPersistsForTextAndImage() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let text = try store.addText(
            "텍스트 출처",
            sourceApp: "텍스트 편집기",
            at: date,
            sourceBundleID: "com.apple.TextEdit"
        )
        let image = try store.addImage(
            ImagePayload(data: Data([1, 2, 3]), width: 2, height: 2, label: "이미지 출처"),
            sourceApp: "Safari",
            at: date.addingTimeInterval(1),
            sourceBundleID: "com.apple.Safari"
        )

        XCTAssertEqual(text.sourceBundleID, "com.apple.TextEdit")
        XCTAssertEqual(image.sourceBundleID, "com.apple.Safari")

        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.map(\.sourceBundleID), ["com.apple.Safari", "com.apple.TextEdit"])
        XCTAssertEqual(reloaded.records.map(\.text), ["이미지 출처", "텍스트 출처"])

        let json = try String(contentsOf: directory.appendingPathComponent("history.json"), encoding: .utf8)
        XCTAssertTrue(json.contains("com.apple.TextEdit"))
        XCTAssertTrue(json.contains("com.apple.Safari"))
        XCTAssertTrue(json.contains("sourceBundleID"))
    }

    func testLegacyHistoryWithoutSourceBundleIDLoads() throws {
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
        XCTAssertEqual(store.records.first?.sourceApp, "메모")
        XCTAssertNil(store.records.first?.sourceBundleID)
        XCTAssertNil(
            ClipboardSource.iconAppPath(
                bundleID: store.records.first?.sourceBundleID,
                resolvedAppPath: "/System/Applications/TextEdit.app"
            )
        )
    }

    func testMissingSourceAndMissingAppUseDefaultIcon() {
        XCTAssertNil(ClipboardSource.iconAppPath(bundleID: nil, resolvedAppPath: "/Applications/Safari.app"))
        XCTAssertNil(ClipboardSource.iconAppPath(bundleID: "", resolvedAppPath: "/Applications/Safari.app"))
        XCTAssertNil(ClipboardSource.iconAppPath(bundleID: "   ", resolvedAppPath: "/Applications/Safari.app"))
        XCTAssertNil(ClipboardSource.iconAppPath(bundleID: "com.example.gone", resolvedAppPath: nil))
        XCTAssertNil(ClipboardSource.iconAppPath(bundleID: "com.example.gone", resolvedAppPath: ""))
        XCTAssertEqual(
            ClipboardSource.iconAppPath(
                bundleID: "com.apple.Safari",
                resolvedAppPath: "/Applications/Safari.app"
            ),
            "/Applications/Safari.app"
        )
    }

    func testDedupeUpdatesSourceBundleIDAndReloadKeepsIt() throws {
        let store = try ClipboardHistoryStore(directory: directory)
        let first = try store.addText(
            "같은 글",
            sourceApp: "텍스트 편집기",
            sourceBundleID: "com.apple.TextEdit"
        )
        let again = try store.addText(
            "같은 글",
            sourceApp: "Safari",
            sourceBundleID: "com.apple.Safari"
        )
        XCTAssertEqual(again.id, first.id)
        XCTAssertEqual(store.records.first?.sourceBundleID, "com.apple.Safari")

        try store.touch(first.id)
        XCTAssertEqual(store.records.first?.sourceBundleID, "com.apple.Safari")

        store.flush()
        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.first?.sourceBundleID, "com.apple.Safari")
    }

    func testIngestReadsFrontmostOnceForTextImageAndFile() {
        let own: Set<String> = ["com.sirchr.app"]
        var reads = 0
        let finder = ClipboardSourceApp(name: "Finder", bundleID: "com.apple.finder")
        let safari = ClipboardSourceApp(name: "Safari", bundleID: "com.apple.Safari")
        let ingest = ClipboardSource.ingestSource(
            readingFrontmost: {
                reads += 1
                return reads == 1 ? finder : safari
            },
            ownBundleIDs: own,
            previousLastForeign: nil
        )
        XCTAssertEqual(reads, 1)
        XCTAssertEqual(ingest.source, finder)
        XCTAssertEqual(ingest.lastForeign, finder)

        // Text, image, and file copies all use this one snapshot.
        let kinds = ["text", "image", "file"]
        XCTAssertEqual(Set(kinds.map { _ in ingest.source?.bundleID }), ["com.apple.finder"])
        XCTAssertEqual(reads, 1)
    }

    func testSirchrFrontmostKeepsLastForeignApp() {
        let own: Set<String> = ["com.sirchr.app"]
        XCTAssertEqual(
            ClipboardSource.recordedBundleID(
                frontmostBundleID: "com.apple.TextEdit",
                ownBundleIDs: own,
                lastForeignBundleID: "com.apple.Safari"
            ),
            "com.apple.TextEdit"
        )
        XCTAssertEqual(
            ClipboardSource.recordedBundleID(
                frontmostBundleID: "com.sirchr.app",
                ownBundleIDs: own,
                lastForeignBundleID: "com.apple.finder"
            ),
            "com.apple.finder"
        )
        XCTAssertNil(
            ClipboardSource.recordedBundleID(
                frontmostBundleID: "com.sirchr.app",
                ownBundleIDs: own,
                lastForeignBundleID: nil
            )
        )
        XCTAssertEqual(
            ClipboardSource.recordedBundleID(
                frontmostBundleID: nil,
                ownBundleIDs: own,
                lastForeignBundleID: "com.apple.Preview"
            ),
            "com.apple.Preview"
        )
    }

    func testRecordedSourceKeepsNameAndBundleIDFromTheSameFrontmostApp() {
        let own: Set<String> = ["com.sirchr.app"]
        let safari = ClipboardSourceApp(name: "Safari", bundleID: "com.apple.Safari")
        let textEdit = ClipboardSourceApp(name: "텍스트 편집기", bundleID: "com.apple.TextEdit")

        XCTAssertEqual(
            ClipboardSource.recordedSource(frontmost: safari, ownBundleIDs: own, lastForeign: textEdit),
            safari
        )
        XCTAssertEqual(
            ClipboardSource.recordedSource(frontmost: textEdit, ownBundleIDs: own, lastForeign: safari),
            textEdit
        )
    }

    func testSirchrFrontmostKeepsLastForeignNameAndBundleIDTogether() {
        let own: Set<String> = ["com.sirchr.app"]
        let last = ClipboardSourceApp(name: "Finder", bundleID: "com.apple.finder")
        let sirchr = ClipboardSourceApp(name: "sirchr", bundleID: "com.sirchr.app")

        XCTAssertEqual(
            ClipboardSource.recordedSource(frontmost: sirchr, ownBundleIDs: own, lastForeign: last),
            last
        )
        XCTAssertEqual(
            ClipboardSource.updatedLastForeign(frontmost: sirchr, ownBundleIDs: own, previous: last),
            last
        )
        XCTAssertNil(
            ClipboardSource.recordedSource(frontmost: sirchr, ownBundleIDs: own, lastForeign: nil)
        )
    }

    func testFrontmostAppIsReadOnceAndNameMatchesBundleID() {
        let own: Set<String> = ["com.sirchr.app"]
        var reads = 0
        let source = ClipboardSource.recordedSource(
            readingFrontmost: {
                reads += 1
                if reads == 1 {
                    return ClipboardSourceApp(name: "Safari", bundleID: "com.apple.Safari")
                }
                return ClipboardSourceApp(name: "텍스트 편집기", bundleID: "com.apple.TextEdit")
            },
            ownBundleIDs: own,
            lastForeign: ClipboardSourceApp(name: "미리보기", bundleID: "com.apple.Preview")
        )

        XCTAssertEqual(reads, 1)
        XCTAssertEqual(source?.name, "Safari")
        XCTAssertEqual(source?.bundleID, "com.apple.Safari")
    }

    func testFrontmostAppIsReadOnceWhenSirchrIsFrontmost() {
        let own: Set<String> = ["com.sirchr.app"]
        let last = ClipboardSourceApp(name: "Finder", bundleID: "com.apple.finder")
        var reads = 0
        let source = ClipboardSource.recordedSource(
            readingFrontmost: {
                reads += 1
                if reads == 1 {
                    return ClipboardSourceApp(name: "sirchr", bundleID: "com.sirchr.app")
                }
                return ClipboardSourceApp(name: "Safari", bundleID: "com.apple.Safari")
            },
            ownBundleIDs: own,
            lastForeign: last
        )

        XCTAssertEqual(reads, 1)
        XCTAssertEqual(source, last)
    }

    func testCopyAfterTextEditThenSafariThenSirchrUsesSafari() {
        let own: Set<String> = ["com.sirchr.app"]
        let textEdit = ClipboardSourceApp(name: "텍스트 편집기", bundleID: "com.apple.TextEdit")
        let safari = ClipboardSourceApp(name: "Safari", bundleID: "com.apple.Safari")
        let sirchr = ClipboardSourceApp(name: "sirchr", bundleID: "com.sirchr.app")

        var lastForeign: ClipboardSourceApp?
        for frontmost in [textEdit, safari, sirchr] {
            lastForeign = ClipboardSource.updatedLastForeign(
                frontmost: frontmost,
                ownBundleIDs: own,
                previous: lastForeign
            )
        }

        let source = ClipboardSource.recordedSource(
            frontmost: sirchr,
            ownBundleIDs: own,
            lastForeign: lastForeign
        )
        XCTAssertEqual(source?.name, "Safari")
        XCTAssertEqual(source?.bundleID, "com.apple.Safari")
        XCTAssertEqual(source, safari)
    }
}
