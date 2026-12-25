import XCTest
@testable import SirchrCore

final class SearchRegressionTests: XCTestCase {
    func testFalsePositiveQueriesStayAtBaseLevel() {
        XCTAssertEqual(appTitles("map"), ["Maps"])
        XCTAssertEqual(Set(titles("set")), baseSetTitles())
        XCTAssertTrue(titles("abc").isEmpty)
        XCTAssertTrue(titles("ㄱ").isEmpty)
        XCTAssertTrue(titles("pages").isEmpty)
        XCTAssertFalse(titles("helo").contains("CoreLocationAgent"))
        XCTAssertEqual(appTitles("term"), ["Terminal"])
        XCTAssertEqual(Set(appTitles("code")), ["Xcode", "Xcode-27.2"])
        XCTAssertFalse(appTitles("calc").contains("Calendar"))
        XCTAssertTrue(appTitles("calc").contains("Calculator"))
    }

    func testRequiredSearchesStillWork() {
        XCTAssertTrue(appTitles("ㄱㅅㄱ").contains("Calculator"))
        XCTAssertTrue(appTitles("Calclator").contains("Calculator"))
        XCTAssertTrue(appTitles("ㅋㅋㅌ").contains("카카오톡"))
        XCTAssertTrue(appTitles("카ㅋ오").contains("카카오톡"))
        XCTAssertTrue(appTitles("계산기").contains("Calculator"))
        XCTAssertTrue(appTitles("Calculator").contains("Calculator"))
        XCTAssertTrue(appTitles("메모").contains("Notes"))
        XCTAssertTrue(appTitles("Notes").contains("Notes"))
        XCTAssertTrue(appTitles("터미널").contains("Terminal"))
        XCTAssertTrue(appTitles("Terminal").contains("Terminal"))
        XCTAssertEqual(appTitles("계산ㄱ"), ["Calculator"])
    }

    func testSettingsKeywordsStaySubstringOnly() {
        let display = SearchEngine.search(
            query: "display",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [],
            settings: SettingsCatalog.panes
        )
        XCTAssertTrue(display.hits.map(\.title).contains("디스플레이"))

        let choseong = SearchEngine.search(
            query: "ㅂㄹㅌㅅ",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [],
            settings: SettingsCatalog.panes
        )
        XCTAssertEqual(choseong.hits.map(\.title), ["블루투스"])

        // A keyword typo must not match when the pane name itself does not.
        let keywordTypo = SearchEngine.search(
            query: "bluetoof",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [],
            settings: SettingsCatalog.panes.filter { $0.id == "bluetooth" }
        )
        XCTAssertTrue(keywordTypo.isEmpty)
    }

    private func titles(_ query: String) -> [String] {
        result(query).hits.map(\.title)
    }

    private func appTitles(_ query: String) -> [String] {
        result(query).sections.first { $0.kind == .apps }?.hits.map(\.title) ?? []
    }

    private func result(_ query: String) -> SearchResult {
        SearchEngine.search(
            query: query,
            scope: .appsAndSettings,
            clipboard: [],
            apps: SearchFixture.apps,
            settings: SettingsCatalog.panes
        )
    }

    /// Base substring search for "set" on this fixture: names or keywords containing "set".
    private func baseSetTitles() -> Set<String> {
        var titles: Set<String> = []
        for app in SearchFixture.apps {
            let names = [app.name] + app.aliases
            if names.contains(where: { TextMatch.contains($0, query: "set") }) {
                titles.insert(app.name)
            }
        }
        for pane in SettingsCatalog.panes {
            if TextMatch.contains(pane.name, query: "set")
                || pane.keywords.contains(where: { TextMatch.contains($0, query: "set") }) {
                titles.insert(pane.name)
            }
        }
        return titles
    }
}
