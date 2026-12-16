import XCTest
@testable import SirchrCore

final class AppBundleFinderTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-apps-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func testHiddenFlagDoesNotExcludeAnApp() {
        let visible = AppDirectoryEntry(
            name: "Safari.app",
            pathExtension: "app",
            isDirectory: false,
            isSymbolicLink: true,
            isHidden: false
        )
        var hidden = visible
        hidden.isHidden = true
        XCTAssertEqual(AppDirectoryRules.decision(for: visible), .application)
        XCTAssertEqual(AppDirectoryRules.decision(for: hidden), .application)
    }

    func testDotfilesAndNonAppSymlinksAreSkipped() {
        let dotApp = AppDirectoryEntry(
            name: ".Secret.app",
            pathExtension: "app",
            isDirectory: true,
            isSymbolicLink: false,
            isHidden: true
        )
        let linkedFolder = AppDirectoryEntry(
            name: "Cryptex",
            pathExtension: "",
            isDirectory: true,
            isSymbolicLink: true,
            isHidden: false
        )
        let folder = AppDirectoryEntry(
            name: "Utilities",
            pathExtension: "",
            isDirectory: true,
            isSymbolicLink: false,
            isHidden: false
        )
        XCTAssertEqual(AppDirectoryRules.decision(for: dotApp), .skip)
        XCTAssertEqual(AppDirectoryRules.decision(for: linkedFolder), .skip)
        XCTAssertEqual(AppDirectoryRules.decision(for: folder), .descend)
    }

    func testHiddenSymlinkAppIsCollected() {
        let root = URL(fileURLWithPath: "/Applications", isDirectory: true)
        let safari = URL(fileURLWithPath: "/Applications/Safari.app", isDirectory: false)
        let found = AppBundleFinder.collect(
            roots: [root],
            children: { url in
                url.path == root.path ? [safari] : []
            },
            describe: { url in
                if url.lastPathComponent == "Safari.app" {
                    return AppDirectoryEntry(
                        name: "Safari.app",
                        pathExtension: "app",
                        isDirectory: false,
                        isSymbolicLink: true,
                        isHidden: true
                    )
                }
                return AppDirectoryEntry(
                    name: url.lastPathComponent,
                    pathExtension: "",
                    isDirectory: true,
                    isSymbolicLink: false,
                    isHidden: false
                )
            }
        )
        XCTAssertEqual(found, [safari])
    }

    func testRealSymlinkAppIsCollectedOnce() throws {
        let applications = directory.appendingPathComponent("Applications", isDirectory: true)
        let cryptex = directory.appendingPathComponent("Cryptex", isDirectory: true)
        let safariTarget = cryptex.appendingPathComponent("Safari.app", isDirectory: true)
        try FileManager.default.createDirectory(at: safariTarget, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
        let safariLink = applications.appendingPathComponent("Safari.app")
        try FileManager.default.createSymbolicLink(
            atPath: safariLink.path,
            withDestinationPath: "../Cryptex/Safari.app"
        )
        try FileManager.default.createDirectory(
            at: applications.appendingPathComponent("Notes.app", isDirectory: true),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: applications.appendingPathComponent(".Secret.app", isDirectory: true),
            withIntermediateDirectories: true
        )
        let terminal = applications
            .appendingPathComponent("Utilities", isDirectory: true)
            .appendingPathComponent("Terminal.app", isDirectory: true)
        try FileManager.default.createDirectory(at: terminal, withIntermediateDirectories: true)
        try Data("nope".utf8).write(to: applications.appendingPathComponent("readme.txt"))

        let found = AppBundleFinder.collect(roots: [applications], alsoIncluding: [safariTarget])
        let names = Set(found.map { $0.deletingPathExtension().lastPathComponent })
        XCTAssertEqual(names, ["Safari", "Notes", "Terminal"])
        let safaris = found.filter { $0.lastPathComponent == "Safari.app" }
        XCTAssertEqual(safaris.count, 1)
        XCTAssertEqual(safaris.first?.standardizedFileURL.path, safariLink.standardizedFileURL.path)
    }
}
