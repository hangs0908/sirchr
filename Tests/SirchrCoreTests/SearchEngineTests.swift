import XCTest
@testable import SirchrCore

final class SearchEngineTests: XCTestCase {
    private let diskUtility = AppEntry(
        name: "디스크 유틸리티",
        path: "/System/Applications/Utilities/디스크 유틸리티.app"
    )
    private let safari = AppEntry(name: "Safari", path: "/Applications/Safari.app")
    private let displays = SettingsPane(
        id: "displays",
        name: "디스플레이",
        keywords: ["Display", "Displays"],
        url: "x-apple.systempreferences:com.apple.Displays-Settings.extension"
    )
    private let sound = SettingsPane(
        id: "sound",
        name: "사운드",
        keywords: ["Sound"],
        url: "x-apple.systempreferences:com.apple.Sound-Settings.extension"
    )

    func testEmptyQueryShowsClipboardIncludingImagesAndHidesApps() {
        let result = SearchEngine.search(
            query: "",
            scope: .all,
            clipboard: sampleClipboard(),
            apps: [diskUtility, safari],
            settings: [displays, sound]
        )
        XCTAssertEqual(result.sections.map(\.kind), [.clipboard])
        XCTAssertEqual(result.hits.map(\.title), [
            "디자인 시안 검토 메모 - 디자인 토큰",
            "스크린샷 2026-12-16",
            "디스플레이 밝기 메모: 밤에 40%"
        ])
        XCTAssertFalse(result.showsImageNote)
    }

    func testTypedQueryGroupsAppsThenSettingsThenClipboardText() {
        let result = SearchEngine.search(
            query: "디",
            scope: .all,
            clipboard: sampleClipboard(),
            apps: [diskUtility, safari],
            settings: [displays, sound]
        )
        XCTAssertEqual(result.sections.map(\.kind), [.apps, .settings, .clipboard])
        XCTAssertEqual(titles(in: result, kind: .apps), ["디스크 유틸리티"])
        XCTAssertEqual(titles(in: result, kind: .settings), ["디스플레이"])
        XCTAssertEqual(titles(in: result, kind: .clipboard), [
            "디자인 시안 검토 메모 - 디자인 토큰",
            "디스플레이 밝기 메모: 밤에 40%"
        ])
        XCTAssertTrue(result.showsImageNote)
        XCTAssertFalse(result.hits.contains { hit in
            if case .clipboard(let record) = hit { return record.kind == .image }
            return false
        })
    }

    func testImageTitlesAreExcludedFromTypedSearch() {
        let result = SearchEngine.search(
            query: "스크린샷",
            scope: .all,
            clipboard: sampleClipboard(),
            apps: [],
            settings: []
        )
        XCTAssertTrue(result.isEmpty)
        XCTAssertTrue(result.showsImageNote)
    }

    func testScopesFilterGroups() {
        let clipboardOnly = SearchEngine.search(
            query: "디",
            scope: .clipboard,
            clipboard: sampleClipboard(),
            apps: [diskUtility],
            settings: [displays]
        )
        XCTAssertEqual(clipboardOnly.sections.map(\.kind), [.clipboard])
        XCTAssertTrue(clipboardOnly.showsImageNote)

        let appsOnly = SearchEngine.search(
            query: "디",
            scope: .appsAndSettings,
            clipboard: sampleClipboard(),
            apps: [diskUtility],
            settings: [displays]
        )
        XCTAssertEqual(appsOnly.sections.map(\.kind), [.apps, .settings])
        XCTAssertFalse(appsOnly.showsImageNote)

        let clipboardBrowsing = SearchEngine.search(
            query: "   ",
            scope: .clipboard,
            clipboard: sampleClipboard(),
            apps: [diskUtility],
            settings: [displays]
        )
        XCTAssertEqual(clipboardBrowsing.hits.count, 3)

        let appsNeedTyping = SearchEngine.search(
            query: "",
            scope: .appsAndSettings,
            clipboard: sampleClipboard(),
            apps: [diskUtility],
            settings: [displays]
        )
        XCTAssertTrue(appsNeedTyping.isEmpty)
    }

    func testMatchingIsCaseInsensitiveAndHighlightsEveryOccurrence() {
        let result = SearchEngine.search(
            query: "safari",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [safari, diskUtility],
            settings: []
        )
        XCTAssertEqual(titles(in: result, kind: .apps), ["Safari"])

        let keyword = SearchEngine.search(
            query: "display",
            scope: .all,
            clipboard: [],
            apps: [],
            settings: [displays, sound]
        )
        XCTAssertEqual(titles(in: keyword, kind: .settings), ["디스플레이"])

        let text = "디자인 시안 검토 메모\n- 디자인 토큰"
        XCTAssertEqual(TextMatch.ranges(in: text, query: "디").count, 2)
        XCTAssertEqual(TextMatch.ranges(in: "Café menu", query: "cafe").count, 1)
        XCTAssertTrue(TextMatch.ranges(in: "Café menu", query: "   ").isEmpty)
    }

    func testManyClipboardMatchesDoNotMoveTheAppSection() {
        let clips = (0..<20).map { index in
            textRecord("디자인 메모 \(index)", offset: TimeInterval(20 - index))
        }
        let result = SearchEngine.search(
            query: "디",
            scope: .all,
            clipboard: clips,
            apps: [diskUtility],
            settings: [displays]
        )
        XCTAssertEqual(result.sections.map(\.kind), [.apps, .settings, .clipboard])
        XCTAssertEqual(result.sections[0].hits.count, 1)
        XCTAssertEqual(result.sections[2].hits.count, 20)
    }

    func testRealSettingsCatalogDeepLinksAndKoreanQuery() {
        XCTAssertEqual(
            SettingsCatalog.pane(id: "displays")?.url,
            "x-apple.systempreferences:com.apple.Displays-Settings.extension"
        )
        XCTAssertEqual(
            SettingsCatalog.pane(id: "bluetooth")?.url,
            "x-apple.systempreferences:com.apple.BluetoothSettings"
        )
        XCTAssertEqual(
            SettingsCatalog.pane(id: "privacy.accessibility")?.url,
            SystemLinks.accessibilityPrivacy
        )
        let result = SearchEngine.search(
            query: "디",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [],
            settings: SettingsCatalog.panes
        )
        XCTAssertTrue(titles(in: result, kind: .settings).contains("디스플레이"))
    }

    func testNavigationEscapeAndFooterFollowTheSelectedKind() {
        XCTAssertEqual(SearchNavigation.move(index: 0, by: -1, count: 4), 0)
        XCTAssertEqual(SearchNavigation.move(index: 3, by: 1, count: 4), 3)
        XCTAssertEqual(SearchNavigation.move(index: 1, by: 1, count: 4), 2)
        XCTAssertEqual(SearchNavigation.cycle(.all, by: 1), .clipboard)
        XCTAssertEqual(SearchNavigation.cycle(.all, by: -1), .appsAndSettings)
        XCTAssertEqual(EscapeRouting.action(for: ""), .close)
        XCTAssertEqual(EscapeRouting.action(for: "디"), .clearQuery)
        XCTAssertEqual(EscapeRouting.action(for: " "), .clearQuery)
        XCTAssertTrue(ClipboardCopyRouting.copiesSelectedItem(selectedIsClipboard: true, queryHasSelection: false))
        XCTAssertFalse(ClipboardCopyRouting.copiesSelectedItem(selectedIsClipboard: true, queryHasSelection: true))
        XCTAssertFalse(ClipboardCopyRouting.copiesSelectedItem(selectedIsClipboard: false, queryHasSelection: false))
        XCTAssertFalse(ClipboardCopyRouting.copiesSelectedItem(selectedIsClipboard: false, queryHasSelection: true))

        let clip = SearchHit.clipboard(textRecord("안녕", offset: 0))
        let app = SearchHit.app(diskUtility)
        let recent = FooterBuilder.make(query: "", hit: clip, resultEmpty: false)
        XCTAssertEqual(recent.primary, .copy)
        XCTAssertTrue(recent.showsPaste && recent.showsDelete && recent.showsTypingHint)
        XCTAssertTrue(recent.showsPin)
        XCTAssertFalse(recent.pinActive)
        XCTAssertEqual(recent.escape, .close)

        let whitespace = FooterBuilder.make(query: " ", hit: clip, resultEmpty: false)
        XCTAssertEqual(whitespace, recent)
        let newline = FooterBuilder.make(query: "\n", hit: clip, resultEmpty: false)
        XCTAssertEqual(newline, recent)

        let typedClip = FooterBuilder.make(query: "안", hit: clip, resultEmpty: false)
        XCTAssertEqual(typedClip.primary, .copy)
        XCTAssertTrue(typedClip.showsPaste)
        XCTAssertFalse(typedClip.showsDelete)
        XCTAssertFalse(typedClip.showsPin)
        XCTAssertEqual(typedClip.escape, .clearQuery)

        let typedApp = FooterBuilder.make(query: "디", hit: app, resultEmpty: false)
        XCTAssertEqual(typedApp.primary, .open)
        XCTAssertFalse(typedApp.showsPaste || typedApp.showsDelete)
        XCTAssertEqual(typedApp.escape, .clearQuery)

        let none = FooterBuilder.make(query: "없는말", hit: nil, resultEmpty: true)
        XCTAssertEqual(none.primary, .none)
        XCTAssertEqual(none.escape, .clearQuery)
    }

    func testEmptyQueryClipboardNumbersRunFromOneWithoutGaps() {
        let records = (0..<6).map { index -> ClipboardRecord in
            if index == 1 || index == 4 {
                return imageRecord(label: "그림 \(index)", offset: TimeInterval(index))
            }
            return textRecord("글 \(index)", offset: TimeInterval(index))
        }
        let result = SearchEngine.search(
            query: "",
            scope: .all,
            clipboard: records,
            apps: [safari],
            settings: [displays]
        )
        let hits = result.sections.first { $0.kind == .clipboard }?.hits ?? []
        XCTAssertEqual(hits.count, 6)
        XCTAssertEqual(ClipboardRowNumbers.numbered(hits).map(\.number), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(ClipboardRowNumbers.numbered(hits).map(\.hit.title), hits.map(\.title))
    }

    func testClipboardNumbersFollowListPositionWhenRecordIDsRepeat() {
        let shared = UUID()
        let hits = (0..<6).map { index -> SearchHit in
            let id = index >= 4 ? shared : UUID()
            return .clipboard(textRecord("항목 \(index)", offset: TimeInterval(index), id: id))
        }
        XCTAssertEqual(Set(hits.map(\.id)).count, 5)
        XCTAssertEqual(ClipboardRowNumbers.numbered(hits).map(\.number), [1, 2, 3, 4, 5, 6])
    }

    func testPresentationLabels() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(RelativeTime.korean(from: now.addingTimeInterval(-5), now: now), "방금")
        XCTAssertEqual(RelativeTime.korean(from: now.addingTimeInterval(-120), now: now), "2분 전")
        XCTAssertEqual(RelativeTime.korean(from: now.addingTimeInterval(-11 * 60), now: now), "11분 전")
        XCTAssertEqual(ByteCountFormat.fileSize(1_200_000), "1.2MB")
        XCTAssertEqual(ClipboardPresentation.kindLabel(for: textRecord("https://example.com", offset: 0)), "링크")
        XCTAssertEqual(ClipboardPresentation.kindLabel(for: textRecord("안녕", offset: 0)), "텍스트")
        XCTAssertEqual(ClipboardPresentation.sourceLine("Safari"), "Safari에서 복사")
        XCTAssertNil(ClipboardPresentation.sourceLine(nil))
    }

    private func sampleClipboard() -> [ClipboardRecord] {
        [
            textRecord("디자인 시안 검토 메모\n- 디자인 토큰", offset: 30),
            imageRecord(label: "스크린샷 2026-12-16", offset: 20),
            textRecord("디스플레이 밝기 메모: 밤에 40%", offset: 10)
        ]
    }

    private func textRecord(_ text: String, offset: TimeInterval, id: UUID = UUID()) -> ClipboardRecord {
        ClipboardRecord(
            id: id,
            kind: .text,
            text: text,
            imageHash: nil,
            imageFile: nil,
            byteCount: text.utf8.count,
            width: nil,
            height: nil,
            sourceApp: "메모",
            copiedAt: Date(timeIntervalSince1970: 1_700_000_000 + offset)
        )
    }

    private func imageRecord(label: String, offset: TimeInterval) -> ClipboardRecord {
        ClipboardRecord(
            id: UUID(),
            kind: .image,
            text: label,
            imageHash: "abc",
            imageFile: "abc.bin",
            byteCount: 12,
            width: 100,
            height: 80,
            sourceApp: "미리보기",
            copiedAt: Date(timeIntervalSince1970: 1_700_000_000 + offset)
        )
    }

    private func titles(in result: SearchResult, kind: SectionKind) -> [String] {
        result.sections.first { $0.kind == kind }?.hits.map(\.title) ?? []
    }
}
