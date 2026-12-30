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

        let reloaded = try ClipboardHistoryStore(directory: directory)
        XCTAssertEqual(reloaded.records.first?.sourceBundleID, "com.apple.Safari")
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
}
