import XCTest
@testable import SirchrCore

final class AppUpdateProgressTests: XCTestCase {
    func testPercentIsNilWhenTotalSizeIsUnknown() {
        XCTAssertNil(downloadPercent(bytesReceived: 0, bytesExpected: nil))
        XCTAssertNil(downloadPercent(bytesReceived: 128, bytesExpected: nil))
        XCTAssertNil(downloadPercent(bytesReceived: 128, bytesExpected: -1))
        XCTAssertNil(AppUpdateDownloadProgress(bytesReceived: 50, bytesExpected: nil).percent)
    }

    func testPercentIsNilWhenTotalSizeIsZero() {
        XCTAssertNil(downloadPercent(bytesReceived: 0, bytesExpected: 0))
        XCTAssertNil(downloadPercent(bytesReceived: 10, bytesExpected: 0))
        XCTAssertNil(AppUpdateDownloadProgress(bytesReceived: 0, bytesExpected: 0).percent)
    }

    func testPercentTracksKnownSizeAndClamps() {
        XCTAssertEqual(downloadPercent(bytesReceived: 0, bytesExpected: 200), 0)
        XCTAssertEqual(downloadPercent(bytesReceived: 50, bytesExpected: 200), 25)
        XCTAssertEqual(downloadPercent(bytesReceived: 1, bytesExpected: 3), 33)
        XCTAssertEqual(downloadPercent(bytesReceived: 200, bytesExpected: 200), 100)
        XCTAssertEqual(downloadPercent(bytesReceived: 250, bytesExpected: 200), 100)
        XCTAssertEqual(downloadPercent(bytesReceived: -8, bytesExpected: 200), 0)
    }

    func testSessionMovesFromCheckToDownloadProgressThenInstalling() {
        var session = AppUpdateSession()
        session.startCheck()
        XCTAssertEqual(session.phase, .checking)

        session.startDownload()
        XCTAssertEqual(session.phase, .downloading(percent: nil))

        session.reportDownload(AppUpdateDownloadProgress(bytesReceived: 25, bytesExpected: 100))
        XCTAssertEqual(session.phase, .downloading(percent: 25))

        session.reportDownload(AppUpdateDownloadProgress(bytesReceived: 100, bytesExpected: 100))
        XCTAssertEqual(session.phase, .downloading(percent: 100))

        session.startInstalling()
        XCTAssertEqual(session.phase, .installing)
        XCTAssertEqual(session.phase.statusText, "설치하는 중…")
    }

    func testUnknownAndZeroByteDownloadsStayIndeterminateUntilInstalling() {
        var unknown = AppUpdateSession()
        unknown.startDownload()
        unknown.reportDownload(AppUpdateDownloadProgress(bytesReceived: 40, bytesExpected: nil))
        XCTAssertEqual(unknown.phase, .downloading(percent: nil))
        unknown.startInstalling()
        XCTAssertEqual(unknown.phase, .installing)

        var empty = AppUpdateSession()
        empty.startDownload()
        empty.reportDownload(AppUpdateDownloadProgress(bytesReceived: 0, bytesExpected: 0))
        XCTAssertEqual(empty.phase, .downloading(percent: nil))
        empty.startInstalling()
        XCTAssertEqual(empty.phase, .installing)
    }

    func testDownloadFailureNeverEntersInstalling() {
        var session = AppUpdateSession()
        session.startCheck()
        session.startDownload()
        session.reportDownload(AppUpdateDownloadProgress(bytesReceived: 10, bytesExpected: 100))
        session.fail(AppUpdateError.network.koreanMessage)
        XCTAssertEqual(session.phase, .failed(AppUpdateError.network.koreanMessage))
        session.startInstalling()
        XCTAssertEqual(session.phase, .failed(AppUpdateError.network.koreanMessage))
        session.reportDownload(AppUpdateDownloadProgress(bytesReceived: 100, bytesExpected: 100))
        XCTAssertEqual(session.phase, .failed(AppUpdateError.network.koreanMessage))
    }

    func testLateProgressDoesNotOverwriteInstalling() {
        var session = AppUpdateSession()
        session.startDownload()
        session.reportDownload(AppUpdateDownloadProgress(bytesReceived: 80, bytesExpected: 100))
        session.startInstalling()
        session.reportDownload(AppUpdateDownloadProgress(bytesReceived: 100, bytesExpected: 100))
        XCTAssertEqual(session.phase, .installing)
    }

    func testInstallingStartsOnlyAfterDownloadFinishes() {
        var session = AppUpdateSession()
        session.startCheck()
        session.startInstalling()
        XCTAssertEqual(session.phase, .checking)
        session.markUpToDate()
        session.startInstalling()
        XCTAssertEqual(session.phase, .upToDate)
    }

    func testRunnerCallsInstallingAfterDownloadAndBeforeUnpack() async throws {
        let installer = RecordingInstaller()
        let downloader = ProgressDownloader()
        let runner = makeRunner(downloader: downloader, installer: installer)
        let offer = sampleOffer()
        let recorder = PhaseRecorder()

        try await runner.install(
            offer,
            onProgress: { progress in
                recorder.append("download:\(progress.percent ?? -1)")
            },
            onInstalling: {
                recorder.append("installing")
                XCTAssertEqual(installer.unpackCount, 0)
                XCTAssertEqual(installer.replaceCount, 0)
            }
        )

        XCTAssertEqual(recorder.phases, ["download:0", "download:50", "download:100", "installing"])
        XCTAssertEqual(installer.unpackCount, 1)
        XCTAssertEqual(installer.replaceCount, 1)
        XCTAssertEqual(downloader.downloadCount, 1)
    }

    func testRunnerDownloadFailureDoesNotStartInstalling() async {
        let installer = RecordingInstaller()
        let downloader = ProgressDownloader()
        downloader.error = AppUpdateError.network
        let runner = makeRunner(downloader: downloader, installer: installer)
        let recorder = PhaseRecorder()

        do {
            try await runner.install(
                sampleOffer(),
                onProgress: { _ in },
                onInstalling: { recorder.markInstalling() }
            )
            XCTFail("download failure should throw")
        } catch {
            XCTAssertEqual(error as? AppUpdateError, .network)
        }

        XCTAssertFalse(recorder.installingStarted)
        XCTAssertEqual(installer.unpackCount, 0)
        XCTAssertEqual(installer.replaceCount, 0)
    }

    func testRunnerZeroByteDownloadStillReachesInstalling() async throws {
        let installer = RecordingInstaller()
        let downloader = ProgressDownloader()
        downloader.progressSteps = [
            AppUpdateDownloadProgress(bytesReceived: 0, bytesExpected: 0)
        ]
        let runner = makeRunner(downloader: downloader, installer: installer)
        let recorder = PhaseRecorder()

        try await runner.install(
            sampleOffer(),
            onProgress: { recorder.appendPercent($0.percent) },
            onInstalling: { recorder.markInstalling() }
        )

        XCTAssertEqual(recorder.percents, [nil])
        XCTAssertTrue(recorder.installingStarted)
        XCTAssertEqual(installer.replaceCount, 1)
    }

    func testRunnerUnknownSizeDownloadStillReachesInstalling() async throws {
        let installer = RecordingInstaller()
        let downloader = ProgressDownloader()
        downloader.progressSteps = [
            AppUpdateDownloadProgress(bytesReceived: 0, bytesExpected: nil),
            AppUpdateDownloadProgress(bytesReceived: 512, bytesExpected: nil)
        ]
        let runner = makeRunner(downloader: downloader, installer: installer)
        let recorder = PhaseRecorder()

        try await runner.install(
            sampleOffer(),
            onProgress: { recorder.appendPercent($0.percent) },
            onInstalling: { recorder.markInstalling() }
        )

        XCTAssertEqual(recorder.percents, [nil, nil])
        XCTAssertTrue(recorder.installingStarted)
    }

    private func makeRunner(
        downloader: ProgressDownloader,
        installer: RecordingInstaller
    ) -> AppUpdateRunner {
        AppUpdateRunner(
            currentVersion: AppVersion(string: "0.9")!,
            installedAppURL: URL(fileURLWithPath: "/tmp/sirchr.app"),
            feed: EmptyFeed(),
            downloader: downloader,
            installer: installer
        )
    }

    private func sampleOffer() -> AppUpdateOffer {
        AppUpdateOffer(
            version: AppVersion(string: "1.0")!,
            assetName: "sirchr-1.0.zip",
            downloadURL: URL(
                string: "https://github.com/hangs0908/sirchr/releases/download/v1.0/sirchr-1.0.zip"
            )!
        )
    }
}

private final class PhaseRecorder: @unchecked Sendable {
    var phases: [String] = []
    var percents: [Int?] = []
    var installingStarted = false

    func append(_ phase: String) {
        phases.append(phase)
    }

    func appendPercent(_ percent: Int?) {
        percents.append(percent)
    }

    func markInstalling() {
        installingStarted = true
    }
}

private final class EmptyFeed: AppUpdateFeed, @unchecked Sendable {
    func latestReleaseJSON() async throws -> Data {
        Data()
    }
}

private final class ProgressDownloader: AppUpdateDownloading, @unchecked Sendable {
    var downloadCount = 0
    var error: Error?
    var progressSteps: [AppUpdateDownloadProgress] = [
        AppUpdateDownloadProgress(bytesReceived: 0, bytesExpected: 100),
        AppUpdateDownloadProgress(bytesReceived: 50, bytesExpected: 100),
        AppUpdateDownloadProgress(bytesReceived: 100, bytesExpected: 100)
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

private final class RecordingInstaller: AppUpdateInstalling, @unchecked Sendable {
    var unpackCount = 0
    var replaceCount = 0

    func unpackApp(fromZip zip: URL, into directory: URL) throws -> URL {
        unpackCount += 1
        _ = zip
        let app = directory.appendingPathComponent("sirchr.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        return app
    }

    func bundleIdentifier(at app: URL) throws -> String {
        _ = app
        return "com.sirchr.app"
    }

    func bundleShortVersion(at app: URL) throws -> AppVersion {
        _ = app
        return AppVersion(string: "1.0")!
    }

    func designatedRequirementOfRunningApp() throws -> String {
        "identifier \"com.sirchr.app\" and certificate leaf = H\"abc\""
    }

    func app(_ app: URL, satisfiesDesignatedRequirement requirement: String) throws -> Bool {
        _ = app
        _ = requirement
        return true
    }

    func directoryIsWritable(_ directory: URL) -> Bool {
        _ = directory
        return true
    }

    func replaceInstalledApp(at installed: URL, with unpacked: URL) throws {
        _ = installed
        _ = unpacked
        replaceCount += 1
    }
}
