import XCTest
@testable import SirchrCore

final class AppBundleNamesTests: XCTestCase {
    func testCollectsPlistLoctableStringsAndFileName() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-names-\(UUID().uuidString)", isDirectory: true)
        let bundle = root.appendingPathComponent("Calculator.app", isDirectory: true)
        let resources = bundle.appendingPathComponent("Contents/Resources", isDirectory: true)
        let ko = resources.appendingPathComponent("ko.lproj", isDirectory: true)
        try FileManager.default.createDirectory(at: ko, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try writePlist(
            [
                "CFBundleDisplayName": "Calculator",
                "CFBundleName": "Calculator"
            ],
            to: bundle.appendingPathComponent("Contents/Info.plist")
        )
        try writePlist(
            [
                "ko": [
                    "CFBundleDisplayName": "계산기",
                    "CFBundleName": "계산기"
                ],
                "en": [
                    "CFBundleDisplayName": "Calculator",
                    "CFBundleName": "Calculator"
                ],
                "ja": [
                    "CFBundleDisplayName": "計算機",
                    "CFBundleName": "計算機"
                ]
            ],
            to: resources.appendingPathComponent("InfoPlist.loctable")
        )
        try writePlist(
            ["CFBundleDisplayName": "계산기", "CFBundleName": "Calc"],
            to: ko.appendingPathComponent("InfoPlist.strings")
        )

        let names = AppBundleNames.collectedNames(at: bundle)
        XCTAssertTrue(names.contains("Calculator"))
        XCTAssertTrue(names.contains("계산기"))
        XCTAssertTrue(names.contains("Calc"))
        XCTAssertFalse(names.contains("計算機"))

        let resolved = AppBundleNames.resolve(bundleURL: bundle, preferredDisplayName: "Calculator")
        XCTAssertEqual(resolved.displayName, "Calculator")
        XCTAssertTrue(resolved.aliases.contains("계산기"))
        XCTAssertFalse(resolved.aliases.contains("Calculator"))
    }

    func testRealCalculatorBundleExposesKoreanAndEnglishNames() throws {
        let calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: calculator.path))
        let names = AppBundleNames.collectedNames(at: calculator)
        XCTAssertTrue(names.contains("Calculator"), "names: \(names)")
        XCTAssertTrue(names.contains("계산기"), "names: \(names)")

        let resolved = AppBundleNames.resolve(bundleURL: calculator, preferredDisplayName: "Calculator")
        let entry = AppEntry(name: resolved.displayName, path: calculator.path, aliases: resolved.aliases)
        let korean = SearchEngine.search(
            query: "계산기",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [entry],
            settings: []
        )
        let english = SearchEngine.search(
            query: "Calculator",
            scope: .appsAndSettings,
            clipboard: [],
            apps: [entry],
            settings: []
        )
        XCTAssertEqual(korean.hits.map(\.title), ["Calculator"])
        XCTAssertEqual(english.hits.map(\.title), ["Calculator"])
    }

    private func writePlist(_ object: [String: Any], to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
        try data.write(to: url)
    }
}
