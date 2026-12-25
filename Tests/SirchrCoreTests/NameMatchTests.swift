import XCTest
@testable import SirchrCore

final class NameMatchTests: XCTestCase {
    private let kakao = AppEntry(
        name: "카카오톡",
        path: "/Applications/KakaoTalk.app",
        aliases: ["KakaoTalk", "카카오톡"]
    )
    private let calculator = AppEntry(
        name: "계산기",
        path: "/System/Applications/Calculator.app",
        aliases: ["Calculator"]
    )
    private let calculatorEnglishDisplay = AppEntry(
        name: "Calculator",
        path: "/System/Applications/Calculator.app",
        aliases: ["계산기"]
    )
    private let safari = AppEntry(name: "Safari", path: "/Applications/Safari.app")
    private let notes = AppEntry(name: "Notes", path: "/System/Applications/Notes.app", aliases: ["메모"])
    private let diskUtility = AppEntry(
        name: "디스크 유틸리티",
        path: "/System/Applications/Utilities/Disk Utility.app",
        aliases: ["Disk Utility"]
    )

    func testChoseongFindsKakaoTalk() {
        XCTAssertEqual(HangulText.choseongString("카카오톡"), "ㅋㅋㅇㅌ")
        XCTAssertTrue(HangulText.matches("카카오톡", query: "ㅋㅋㅌ"))
        XCTAssertEqual(appTitles(query: "ㅋㅋㅌ"), ["카카오톡"])
    }

    func testMixedChoseongAndSyllablesMatch() {
        XCTAssertTrue(HangulText.matches("카카오톡", query: "카ㅋ오"))
        XCTAssertEqual(appTitles(query: "카ㅋ오"), ["카카오톡"])
        XCTAssertEqual(appTitles(query: "ㄱㅅㄱ"), ["계산기"])
    }

    func testComposingJamoMatchesTheSameApp() {
        XCTAssertEqual(HangulText.compose("ㅋㅏㅋㅏㅇㅗㅌㅗㄱ"), "카카오톡")
        XCTAssertEqual(HangulText.compose("ㄱㅏㄱ"), "각")
        XCTAssertEqual(HangulText.compose("ㄱㅏㄱㅏ"), "가가")
        XCTAssertEqual(appTitles(query: "ㅋㅏㅋㅏㅇㅗㅌㅗㄱ"), ["카카오톡"])
        XCTAssertEqual(appTitles(query: "카ㅋ"), ["카카오톡"])
        XCTAssertEqual(appTitles(query: "ㅋㅋ"), ["카카오톡"])
    }

    func testFuzzyAllowsShortTyposAndRejectsUnrelatedNames() {
        XCTAssertEqual(FuzzyMatch.damerauLevenshtein("calculator", "calclator", limit: 2), 1)
        XCTAssertEqual(FuzzyMatch.damerauLevenshtein("calculator", "caculator", limit: 2), 1)
        XCTAssertEqual(appTitles(query: "Calclator", apps: [calculatorEnglishDisplay, safari, notes]), ["Calculator"])
        XCTAssertEqual(appTitles(query: "계산긔", apps: [calculator, safari]), ["계산기"])
        XCTAssertEqual(appTitles(query: "Ntoes", apps: [notes, safari, calculatorEnglishDisplay]), ["Notes"])
        XCTAssertTrue(appTitles(query: "zzzzzz", apps: [safari, notes, calculatorEnglishDisplay]).isEmpty)
        XCTAssertTrue(appTitles(query: "xy", apps: [safari, notes]).isEmpty)
    }

    func testEnglishAndKoreanNamesFindTheSameApp() {
        XCTAssertEqual(appTitles(query: "계산기", apps: [calculatorEnglishDisplay, safari]), ["Calculator"])
        XCTAssertEqual(appTitles(query: "Calculator", apps: [calculator, safari]), ["계산기"])
        XCTAssertEqual(appTitles(query: "Disk Utility", apps: [diskUtility, safari]), ["디스크 유틸리티"])
        XCTAssertEqual(appTitles(query: "메모", apps: [notes, safari]), ["Notes"])
    }

    func testRankingPrefersExactThenPrefixThenSubstringThenChoseongThenFuzzy() {
        let exact = AppEntry(name: "Calc", path: "/Apps/Calc.app")
        let prefix = AppEntry(name: "Calculator", path: "/Apps/Calculator.app")
        let substring = AppEntry(name: "MyCalc Pro", path: "/Apps/MyCalc.app")
        let choseong = AppEntry(name: "카카오톡", path: "/Apps/Kakao.app")
        let fuzzy = AppEntry(name: "Calk", path: "/Apps/Calk.app")
        let ranked = appTitles(
            query: "Calc",
            apps: [fuzzy, choseong, substring, prefix, exact]
        )
        // Fuzzy is a fallback, so Calk stays hidden while stricter Calc matches exist.
        XCTAssertEqual(ranked, ["Calc", "Calculator", "MyCalc Pro"])
        XCTAssertEqual(appTitles(query: "Calx", apps: [fuzzy]), ["Calk"])

        let choseongOverFuzzy = appTitles(
            query: "ㅋㅋㅌ",
            apps: [
                AppEntry(name: "카카오톰", path: "/Apps/KakaoTom.app"),
                kakao
            ]
        )
        XCTAssertEqual(choseongOverFuzzy, ["카카오톡", "카카오톰"])

        XCTAssertEqual(NameMatch.rank(query: "Safari", name: "Safari"), .exact)
        XCTAssertEqual(NameMatch.rank(query: "Saf", name: "Safari"), .prefix)
        XCTAssertEqual(NameMatch.rank(query: "far", name: "Safari"), .substring)
        XCTAssertEqual(NameMatch.rank(query: "ㅋㅋㅌ", name: "카카오톡"), .choseong)
        XCTAssertEqual(NameMatch.rank(query: "Safarii", name: "Safari"), .fuzzy)
        XCTAssertLessThan(MatchRank.exact, MatchRank.prefix)
        XCTAssertLessThan(MatchRank.prefix, MatchRank.substring)
        XCTAssertLessThan(MatchRank.substring, MatchRank.choseong)
        XCTAssertLessThan(MatchRank.choseong, MatchRank.fuzzy)
    }

    func testExistingSubstringSearchStillWinsOverLooserMatches() {
        let result = SearchEngine.search(
            query: "디",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [diskUtility, safari, calculator],
            settings: []
        )
        XCTAssertEqual(result.hits.map(\.title), ["디스크 유틸리티"])

        let safariResult = SearchEngine.search(
            query: "safari",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [safari, notes],
            settings: []
        )
        XCTAssertEqual(safariResult.hits.map(\.title), ["Safari"])
    }

    func testClipboardSearchStaysSubstringAndKeepsPinnedOrder() {
        let pinned = clip("카카오톡 메모", copied: 10, pinned: true, pinnedAt: 40)
        let recent = clip("다른 카카오톡 대화", copied: 30)
        let choseongOnly = clip(" unrelated", copied: 20)
        let result = SearchEngine.search(
            query: "ㅋㅋㅌ",
            scope: .all,
            clipboard: [recent, choseongOnly, pinned],
            apps: [kakao],
            settings: []
        )
        XCTAssertEqual(result.sections.map(\.kind), [.apps])
        XCTAssertEqual(result.hits.map(\.title), ["카카오톡"])

        let textResult = SearchEngine.search(
            query: "카카오톡",
            scope: .clipboard,
            clipboard: [recent, choseongOnly, pinned],
            apps: [kakao],
            settings: []
        )
        XCTAssertEqual(textResult.hits.map(\.title), ["카카오톡 메모", "다른 카카오톡 대화"])
        XCTAssertTrue(ClipboardListOrder.showsDivider(
            before: textResult.hits[1],
            previous: textResult.hits[0]
        ))
    }

    func testIgnoringAnAliasWouldMissTheOtherLanguage() {
        XCTAssertNil(NameMatch.rank(query: "계산기", names: ["Calculator"]))
        XCTAssertEqual(NameMatch.rank(query: "계산기", names: ["Calculator", "계산기"]), .exact)
    }

    func testTwoLetterTyposDoNotFuzzyMatch() {
        XCTAssertNil(FuzzyMatch.maxDistance(for: 2))
        XCTAssertFalse(FuzzyMatch.matches(name: "Notes", query: "Nt"))
        XCTAssertTrue(appTitles(query: "Nt", apps: [notes, safari]).isEmpty)
        XCTAssertTrue(appTitles(query: "Sx", apps: [safari, notes]).isEmpty)
    }

    func testLongQueriesAllowTwoCharacterTypos() {
        XCTAssertEqual(FuzzyMatch.maxDistance(for: 8), 2)
        XCTAssertEqual(FuzzyMatch.maxDistance(for: 10), 2)
        XCTAssertEqual(FuzzyMatch.damerauLevenshtein("calculator", "calcxlator", limit: 2), 1)
        XCTAssertEqual(FuzzyMatch.damerauLevenshtein("calculator", "calxulatox", limit: 3), 2)
        XCTAssertTrue(FuzzyMatch.matches(name: "Calculator", query: "calxulatox"))
        XCTAssertEqual(
            appTitles(query: "calxulatox", apps: [calculatorEnglishDisplay, safari, notes]),
            ["Calculator"]
        )
        XCTAssertFalse(FuzzyMatch.matches(name: "Calculator", query: "cxlxulatox"))
    }

    func testComposingJamoVowelFindsTheApp() {
        XCTAssertEqual(HangulText.compose("ㅋㅏ"), "카")
        XCTAssertEqual(HangulText.composeForSearch("ㅋㅏ"), "카")
        XCTAssertEqual(appTitles(query: "ㅋㅏ", apps: [kakao, calculator, safari]), ["카카오톡"])
        XCTAssertEqual(NameMatch.rank(query: "ㅋㅏ", name: "카카오톡"), .prefix)
    }

    func testFullComposeCandidateFindsNamesThatSearchComposeLeavesSplit() {
        XCTAssertEqual(HangulText.compose("가ㄱ나"), "각나")
        XCTAssertEqual(HangulText.composeForSearch("가ㄱ나"), "가ㄱ나")
        let app = AppEntry(name: "각나라", path: "/Apps/Gaknara.app")
        XCTAssertEqual(appTitles(query: "가ㄱ나", apps: [app, safari]), ["각나라"])
    }

    func testLegacyAppEntryJSONWithoutAliasesDecodes() throws {
        let json = Data(#"{"name":"Safari","path":"/Applications/Safari.app"}"#.utf8)
        let entry = try JSONDecoder().decode(AppEntry.self, from: json)
        XCTAssertEqual(entry.name, "Safari")
        XCTAssertEqual(entry.path, "/Applications/Safari.app")
        XCTAssertEqual(entry.aliases, [])
    }

    func testSingleChoseongDoesNotMatch() {
        XCTAssertFalse(HangulText.matches("카카오톡", query: "ㄱ"))
        XCTAssertFalse(HangulText.matches("계산기", query: "ㄱ"))
        XCTAssertTrue(appTitles(query: "ㄱ").isEmpty)
    }

    private func appTitles(query: String, apps: [AppEntry]? = nil) -> [String] {
        let result = SearchEngine.search(
            query: query,
            scope: .appsAndSettings,
            clipboard: [],
            apps: apps ?? [kakao, calculator, safari, notes, diskUtility],
            settings: []
        )
        return result.sections.first { $0.kind == .apps }?.hits.map(\.title) ?? []
    }

    private func clip(
        _ text: String,
        copied: TimeInterval,
        pinned: Bool = false,
        pinnedAt: TimeInterval? = nil
    ) -> ClipboardRecord {
        ClipboardRecord(
            id: UUID(),
            kind: .text,
            text: text,
            imageHash: nil,
            imageFile: nil,
            byteCount: text.utf8.count,
            width: nil,
            height: nil,
            sourceApp: "메모",
            copiedAt: Date(timeIntervalSince1970: 1_700_000_000 + copied),
            pinned: pinned,
            pinnedAt: pinnedAt.map { Date(timeIntervalSince1970: 1_700_000_000 + $0) }
        )
    }
}
