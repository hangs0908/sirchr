import XCTest
@testable import SirchrCore

final class AppUpdateTests: XCTestCase {
    func testVersionParsesPlainAndTaggedStrings() {
        XCTAssertEqual(AppVersion(string: "1.0")?.components, [1, 0])
        XCTAssertEqual(AppVersion(string: "v1.0")?.components, [1, 0])
        XCTAssertEqual(AppVersion(string: "V2.3.4")?.components, [2, 3, 4])
        XCTAssertEqual(AppVersion(string: " 1.10 ")?.description, "1.10")
        XCTAssertNil(AppVersion(string: ""))
        XCTAssertNil(AppVersion(string: "v"))
        XCTAssertNil(AppVersion(string: "1.0-beta"))
        XCTAssertNil(AppVersion(string: "1..0"))
        XCTAssertNil(AppVersion(string: "latest"))
    }

    func testVersionCompareIsNumericNotLexicographic() {
        let older = AppVersion(string: "1.9")!
        let newer = AppVersion(string: "1.10")!
        XCTAssertLessThan(older, newer)
        XCTAssertGreaterThan(newer, older)
        XCTAssertEqual(AppVersion(string: "1.0"), AppVersion(string: "1.0.0"))
        XCTAssertEqual(AppVersion(string: "v1.0"), AppVersion(string: "1.0"))
        XCTAssertLessThan(AppVersion(string: "0.9")!, AppVersion(string: "1.0")!)
        XCTAssertFalse(AppVersion(string: "1.0")! < AppVersion(string: "1.0.0")!)
    }

    func testParseReleaseReadsTagAndDownloadURL() throws {
        let release = try parseGitHubRelease(sampleReleaseJSON())
        XCTAssertEqual(release.tagName, "v1.0")
        XCTAssertEqual(release.assets.map(\.name), ["notes.txt", "sirchr-1.0.zip"])
        XCTAssertEqual(
            release.assets.last?.downloadURL.absoluteString,
            "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip"
        )
    }

    func testParseReleaseRejectsNonGitHubDownloadURL() throws {
        let data = Data(
            """
            {
              "tag_name": "v1.0",
              "assets": [
                {
                  "name": "sirchr-1.0.zip",
                  "browser_download_url": "file:///tmp/sirchr-1.0.zip"
                }
              ]
            }
            """.utf8
        )
        let blocked = try parseGitHubRelease(data)
        XCTAssertTrue(blocked.assets.isEmpty)
        let allowed = try parseGitHubRelease(data, allowLocalFile: true)
        XCTAssertEqual(allowed.assets.map(\.name), ["sirchr-1.0.zip"])
        XCTAssertFalse(
            isAllowedUpdateDownloadURL(URL(string: "https://example.test/sirchr-1.0.zip")!, allowLocalFile: false)
        )
        XCTAssertTrue(
            isAllowedUpdateDownloadURL(
                URL(string: "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip")!,
                allowLocalFile: false
            )
        )
    }

    func testParseReleaseRejectsBrokenJSON() {
        XCTAssertThrowsError(try parseGitHubRelease(Data("not-json".utf8))) { error in
            XCTAssertEqual(error as? AppUpdateError, .invalidRelease)
        }
        XCTAssertThrowsError(try parseGitHubRelease(Data(#"{"assets":[]}"#.utf8))) { error in
            XCTAssertEqual(error as? AppUpdateError, .invalidRelease)
        }
    }

    func testSelectAssetRequiresMatchingZipName() throws {
        let release = try parseGitHubRelease(sampleReleaseJSON())
        let offer = try selectUpdateAsset(from: release)
        XCTAssertEqual(offer.version, AppVersion(string: "1.0"))
        XCTAssertEqual(offer.assetName, "sirchr-1.0.zip")

        let missing = GitHubRelease(
            tagName: "v1.1",
            assets: [
                GitHubReleaseAsset(
                    name: "sirchr-1.0.zip",
                    downloadURL: URL(string: "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip")!
                )
            ]
        )
        XCTAssertThrowsError(try selectUpdateAsset(from: missing)) { error in
            XCTAssertEqual(error as? AppUpdateError, .noAsset)
        }
    }

    func testEvaluateUpdateUsesNumericCompare() throws {
        let release = try parseGitHubRelease(sampleReleaseJSON())
        XCTAssertEqual(
            try evaluateUpdate(current: AppVersion(string: "1.0")!, release: release),
            .upToDate
        )
        XCTAssertEqual(
            try evaluateUpdate(current: AppVersion(string: "1.0.0")!, release: release),
            .upToDate
        )
        XCTAssertEqual(
            try evaluateUpdate(current: AppVersion(string: "1.1")!, release: release),
            .upToDate
        )
        guard case .available(let offer) = try evaluateUpdate(
            current: AppVersion(string: "0.9")!,
            release: release
        ) else {
            return XCTFail("0.9 should see 1.0 as an update")
        }
        XCTAssertEqual(offer.version.description, "1.0")
    }

    func testSameOrLowerVersionWithoutAssetIsUpToDate() throws {
        let same = GitHubRelease(tagName: "v0.9", assets: [])
        XCTAssertEqual(
            try evaluateUpdate(current: AppVersion(string: "0.9")!, release: same),
            .upToDate
        )
        let older = GitHubRelease(tagName: "v0.8", assets: [])
        XCTAssertEqual(
            try evaluateUpdate(current: AppVersion(string: "0.9")!, release: older),
            .upToDate
        )
        let newer = GitHubRelease(tagName: "v1.0", assets: [])
        XCTAssertThrowsError(try evaluateUpdate(current: AppVersion(string: "0.9")!, release: newer)) { error in
            XCTAssertEqual(error as? AppUpdateError, .noAsset)
        }
    }

    func testFailedRestoreKeepsBackupAndSurfacesPath() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-replace-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let installed = root.appendingPathComponent("sirchr.app", isDirectory: true)
        let staging = root.appendingPathComponent(".sirchr-update-test.app", isDirectory: true)
        let backup = root.appendingPathComponent(".sirchr-backup-test.app", isDirectory: true)
        try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Data("original".utf8).write(to: installed.appendingPathComponent("marker.txt"))
        try Data("new".utf8).write(to: staging.appendingPathComponent("marker.txt"))

        var moves = 0
        do {
            try swapInstalledAppBundle(
                installed: installed,
                staging: staging,
                backup: backup,
                moveItem: { source, destination in
                    moves += 1
                    if moves == 1 {
                        try FileManager.default.moveItem(at: source, to: destination)
                        try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
                        return
                    }
                    throw NSError(domain: "test", code: moves)
                }
            )
            XCTFail("restore failure should throw")
        } catch {
            guard case .restoreFailed(let path) = error as? AppUpdateError else {
                return XCTFail("expected restoreFailed, got \(error)")
            }
            XCTAssertEqual(path, backup.path)
            XCTAssertTrue(AppUpdateError.restoreFailed(backupPath: path).koreanMessage.contains(path))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.appendingPathComponent("marker.txt").path))
        XCTAssertEqual(
            try String(contentsOf: backup.appendingPathComponent("marker.txt"), encoding: .utf8),
            "original"
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
    }

    func testStrictSignatureRejectsExecutableWithAppendedBytes() throws {
        #if canImport(Security)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-sign-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let app = root.appendingPathComponent("Probe.app", isDirectory: true)
        let macOS = app.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        let executable = macOS.appendingPathComponent("Probe")
        try copySystemBinary(to: executable)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleIdentifier</key><string>com.sirchr.probe</string>
        <key>CFBundleExecutable</key><string>Probe</string>
        <key>CFBundlePackageType</key><string>APPL</string>
        </dict></plist>
        """
        try Data(plist.utf8).write(to: app.appendingPathComponent("Contents/Info.plist"))
        try signAdHoc(app)

        let requirement = try AppCodeSignature.designatedRequirement(of: app)
        XCTAssertTrue(try AppCodeSignature.app(app, satisfiesDesignatedRequirement: requirement))

        let handle = try FileHandle(forWritingTo: executable)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("tamper".utf8))

        XCTAssertFalse(try AppCodeSignature.app(app, satisfiesDesignatedRequirement: requirement))
        #else
        throw XCTSkip("strict code signature checks need Security.framework")
        #endif
    }

    private func copySystemBinary(to destination: URL) throws {
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/bin/echo"), to: destination)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
    }

    private func signAdHoc(_ app: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--force", "--sign", "-", app.path]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }

    func testFeedLocationReadsEnvironmentOverride() {
        XCTAssertEqual(
            AppUpdateConfig.feedLocation(environment: [:]),
            .remote(AppUpdateConfig.githubLatestReleaseURL)
        )
        XCTAssertEqual(
            AppUpdateConfig.feedLocation(environment: ["SIRCHR_UPDATE_FEED_URL": "/tmp/latest.json"]),
            .file(URL(fileURLWithPath: "/tmp/latest.json"))
        )
        XCTAssertEqual(
            AppUpdateConfig.feedLocation(environment: [
                "SIRCHR_UPDATE_FEED_URL": "file:///tmp/latest.json"
            ]),
            .file(URL(string: "file:///tmp/latest.json")!)
        )
        XCTAssertEqual(
            AppUpdateConfig.feedLocation(environment: [
                "SIRCHR_UPDATE_FEED_URL": "https://example.test/latest"
            ]),
            .remote(URL(string: "https://example.test/latest")!)
        )
    }

    func testPhaseStatusCopyIsKorean() {
        XCTAssertEqual(AppUpdatePhase.upToDate.statusText, "최신 버전입니다")
        XCTAssertEqual(AppUpdatePhase.checking.statusText, "확인하는 중…")
        XCTAssertEqual(AppUpdatePhase.downloading(percent: 40).statusText, "다운로드하는 중… 40%")
        XCTAssertEqual(AppUpdatePhase.downloading(percent: nil).statusText, "다운로드하는 중…")
        XCTAssertEqual(AppUpdatePhase.installing.statusText, "설치하는 중…")
        XCTAssertTrue(AppUpdatePhase.installing.isBusy)
        XCTAssertFalse(AppUpdatePhase.failed("x").isBusy)
        XCTAssertEqual(AppUpdateError.signatureMismatch.koreanMessage.contains("서명"), true)
        XCTAssertEqual(AppUpdateError.noWritePermission.koreanMessage.contains("권한"), true)
        XCTAssertEqual(AppUpdateError.network.koreanMessage.contains("네트워크"), true)
        XCTAssertEqual(AppUpdateError.noAsset.koreanMessage.contains("업데이트 파일"), true)
    }

    func testRunnerCheckUsesInjectedFeed() async throws {
        let feed = FakeFeed(data: sampleReleaseJSON())
        let runner = makeRunner(feed: feed, installer: FakeInstaller())
        let outcome = try await runner.check()
        guard case .available(let offer) = outcome else {
            return XCTFail("expected an available update")
        }
        XCTAssertEqual(offer.assetName, "sirchr-1.0.zip")
        XCTAssertEqual(feed.fetchCount, 1)
    }

    func testRunnerRejectsSignatureMismatchWithoutReplacing() async throws {
        let installer = FakeInstaller()
        installer.satisfiesRequirement = false
        let runner = makeRunner(installer: installer)
        let offer = AppUpdateOffer(
            version: AppVersion(string: "1.0")!,
            assetName: "sirchr-1.0.zip",
            downloadURL: URL(
                string: "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip"
            )!
        )
        do {
            try await runner.install(offer)
            XCTFail("signature mismatch should throw")
        } catch {
            XCTAssertEqual(error as? AppUpdateError, .signatureMismatch)
        }
        XCTAssertEqual(installer.replaceCount, 0)
        XCTAssertEqual(installer.lastRequirement, "identifier \"com.sirchr.app\" and certificate leaf = H\"abc\"")
    }

    func testRunnerRejectsBundleMismatch() async throws {
        let installer = FakeInstaller()
        installer.bundleID = "com.other.app"
        let runner = makeRunner(installer: installer)
        let offer = AppUpdateOffer(
            version: AppVersion(string: "1.0")!,
            assetName: "sirchr-1.0.zip",
            downloadURL: URL(
                string: "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip"
            )!
        )
        do {
            try await runner.install(offer)
            XCTFail("bundle mismatch should throw")
        } catch {
            XCTAssertEqual(error as? AppUpdateError, .bundleMismatch)
        }
        XCTAssertEqual(installer.replaceCount, 0)
    }

    func testRunnerRejectsVersionMismatch() async throws {
        let installer = FakeInstaller()
        installer.shortVersion = AppVersion(string: "9.9")!
        let runner = makeRunner(installer: installer)
        let offer = AppUpdateOffer(
            version: AppVersion(string: "1.0")!,
            assetName: "sirchr-1.0.zip",
            downloadURL: URL(
                string: "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip"
            )!
        )
        do {
            try await runner.install(offer)
            XCTFail("version mismatch should throw")
        } catch {
            XCTAssertEqual(error as? AppUpdateError, .bundleMismatch)
        }
        XCTAssertEqual(installer.replaceCount, 0)
    }

    func testRunnerRejectsUnwritableInstallDirectory() async throws {
        let installer = FakeInstaller()
        installer.writable = false
        let runner = makeRunner(installer: installer)
        let offer = AppUpdateOffer(
            version: AppVersion(string: "1.0")!,
            assetName: "sirchr-1.0.zip",
            downloadURL: URL(
                string: "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip"
            )!
        )
        do {
            try await runner.install(offer)
            XCTFail("missing write permission should throw")
        } catch {
            XCTAssertEqual(error as? AppUpdateError, .noWritePermission)
        }
        XCTAssertEqual(installer.replaceCount, 0)
    }

    func testRunnerInstallsWhenChecksPass() async throws {
        let installer = FakeInstaller()
        let downloader = FakeDownloader()
        let runner = makeRunner(downloader: downloader, installer: installer)
        let offer = AppUpdateOffer(
            version: AppVersion(string: "1.0")!,
            assetName: "sirchr-1.0.zip",
            downloadURL: URL(
                string: "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip"
            )!
        )
        try await runner.install(offer)
        XCTAssertEqual(downloader.downloadCount, 1)
        XCTAssertEqual(installer.replaceCount, 1)
        XCTAssertEqual(installer.unpackCount, 1)
    }

    func testRunnerMapsFeedFailureToNetwork() async {
        let feed = FakeFeed(data: Data())
        feed.error = AppUpdateError.network
        let runner = makeRunner(feed: feed, installer: FakeInstaller())
        do {
            _ = try await runner.check()
            XCTFail("feed failure should throw")
        } catch {
            XCTAssertEqual(error as? AppUpdateError, .network)
        }
    }

    private func makeRunner(
        feed: FakeFeed = FakeFeed(data: Data()),
        downloader: FakeDownloader = FakeDownloader(),
        installer: FakeInstaller
    ) -> AppUpdateRunner {
        AppUpdateRunner(
            currentVersion: AppVersion(string: "0.9")!,
            installedAppURL: URL(fileURLWithPath: "/tmp/sirchr.app"),
            feed: feed,
            downloader: downloader,
            installer: installer
        )
    }

    private func sampleReleaseJSON() -> Data {
        Data(
            """
            {
              "tag_name": "v1.0",
              "assets": [
                {
                  "name": "notes.txt",
                  "browser_download_url": "https://github.com/hangs0908/sirchr/releases/download/v1.0/notes.txt"
                },
                {
                  "name": "sirchr-1.0.zip",
                  "browser_download_url": "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip"
                }
              ]
            }
            """.utf8
        )
    }
}

private final class FakeFeed: AppUpdateFeed, @unchecked Sendable {
    var data: Data
    var error: Error?
    var fetchCount = 0

    init(data: Data) {
        self.data = data
    }

    func latestReleaseJSON() async throws -> Data {
        fetchCount += 1
        if let error { throw error }
        return data
    }
}

private final class FakeDownloader: AppUpdateDownloading, @unchecked Sendable {
    var downloadCount = 0

    var error: Error?
    var progressSteps: [AppUpdateDownloadProgress] = [
        AppUpdateDownloadProgress(bytesReceived: 3, bytesExpected: 3)
    ]

    func download(
        from url: URL,
        to destination: URL,
        onProgress: @escaping @Sendable (AppUpdateDownloadProgress) -> Void
    ) async throws {
        downloadCount += 1
        _ = url
        if let error { throw error }
        for step in progressSteps {
            onProgress(step)
        }
        try Data("zip".utf8).write(to: destination)
    }
}

private final class FakeInstaller: AppUpdateInstalling, @unchecked Sendable {
    var bundleID = "com.sirchr.app"
    var shortVersion = AppVersion(string: "1.0")!
    var satisfiesRequirement = true
    var writable = true
    var unpackCount = 0
    var replaceCount = 0
    var lastRequirement: String?

    func unpackApp(fromZip zip: URL, into directory: URL) throws -> URL {
        unpackCount += 1
        _ = zip
        let app = directory.appendingPathComponent("sirchr.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        return app
    }

    func bundleIdentifier(at app: URL) throws -> String {
        _ = app
        return bundleID
    }

    func bundleShortVersion(at app: URL) throws -> AppVersion {
        _ = app
        return shortVersion
    }

    func designatedRequirementOfRunningApp() throws -> String {
        "identifier \"com.sirchr.app\" and certificate leaf = H\"abc\""
    }

    func app(_ app: URL, satisfiesDesignatedRequirement requirement: String) throws -> Bool {
        _ = app
        lastRequirement = requirement
        return satisfiesRequirement
    }

    func directoryIsWritable(_ directory: URL) -> Bool {
        _ = directory
        return writable
    }

    func replaceInstalledApp(at installed: URL, with unpacked: URL) throws {
        _ = installed
        _ = unpacked
        replaceCount += 1
    }
}
