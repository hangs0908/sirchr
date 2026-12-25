import AppKit
import Foundation
import Security
import SirchrCore

enum AppUpdateLog {
    static func write(_ message: String) {
        let line = "sirchr-update: \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        try? FileHandle.standardError.write(contentsOf: data)
        if let path = ProcessInfo.processInfo.environment[AppUpdateConfig.logEnvironmentKey],
           !path.isEmpty {
            append(data, to: URL(fileURLWithPath: path))
        }
    }

    private static func append(_ data: Data, to url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: data)
            return
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
    }
}

struct URLSessionUpdateFeed: AppUpdateFeed {
    var location: AppUpdateFeedLocation

    func latestReleaseJSON() async throws -> Data {
        switch location {
        case .file(let url):
            do {
                return try Data(contentsOf: url)
            } catch {
                throw AppUpdateError.network
            }
        case .remote(let url):
            var request = URLRequest(url: url)
            request.setValue("sirchr", forHTTPHeaderField: "User-Agent")
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 404 {
                throw AppUpdateError.noRelease
            }
            guard (200..<300).contains(status) else {
                throw AppUpdateError.network
            }
            return data
        }
    }
}

struct URLSessionUpdateDownloader: AppUpdateDownloading {
    func download(
        from url: URL,
        to destination: URL,
        onProgress: @escaping @Sendable (AppUpdateDownloadProgress) -> Void
    ) async throws {
        if url.isFileURL {
            try copyUpdateFile(from: url, to: destination, onProgress: onProgress)
            return
        }
        var request = URLRequest(url: url)
        request.setValue("sirchr", forHTTPHeaderField: "User-Agent")
        try await downloadUpdateHTTP(request: request, to: destination, onProgress: onProgress)
    }
}

private func expectedByteCount(_ value: Int64) -> Int64? {
    value > 0 ? value : (value == 0 ? 0 : nil)
}

private func replaceItem(at destination: URL, with temporary: URL) throws {
    if FileManager.default.fileExists(atPath: destination.path) {
        try FileManager.default.removeItem(at: destination)
    }
    try FileManager.default.moveItem(at: temporary, to: destination)
}

private func copyUpdateFile(
    from source: URL,
    to destination: URL,
    onProgress: @escaping @Sendable (AppUpdateDownloadProgress) -> Void
) throws {
    let sizeNumber = try FileManager.default.attributesOfItem(atPath: source.path)[.size] as? NSNumber
    let expected = expectedByteCount(sizeNumber?.int64Value ?? -1)
    onProgress(AppUpdateDownloadProgress(bytesReceived: 0, bytesExpected: expected))

    let temporary = destination.appendingPathExtension("partial")
    if FileManager.default.fileExists(atPath: temporary.path) {
        try FileManager.default.removeItem(at: temporary)
    }
    FileManager.default.createFile(atPath: temporary.path, contents: nil)

    guard let input = InputStream(url: source),
          let output = OutputStream(url: temporary, append: false) else {
        throw AppUpdateError.network
    }
    input.open()
    output.open()
    defer {
        input.close()
        output.close()
    }

    let bufferSize = 64 * 1024
    var buffer = [UInt8](repeating: 0, count: bufferSize)
    var received: Int64 = 0
    while true {
        let read = input.read(&buffer, maxLength: bufferSize)
        if read < 0 {
            throw AppUpdateError.network
        }
        if read == 0 {
            break
        }
        var written = 0
        while written < read {
            let wrote = buffer.withUnsafeBytes { raw -> Int in
                guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                return output.write(base.advanced(by: written), maxLength: read - written)
            }
            if wrote <= 0 {
                throw AppUpdateError.network
            }
            written += wrote
        }
        received += Int64(read)
        onProgress(AppUpdateDownloadProgress(bytesReceived: received, bytesExpected: expected))
    }
    if input.streamError != nil || output.streamError != nil {
        throw AppUpdateError.network
    }
    try replaceItem(at: destination, with: temporary)
    onProgress(AppUpdateDownloadProgress(bytesReceived: received, bytesExpected: expected ?? received))
}

private func downloadUpdateHTTP(
    request: URLRequest,
    to destination: URL,
    onProgress: @escaping @Sendable (AppUpdateDownloadProgress) -> Void
) async throws {
    let client = UpdateHTTPDownload(destination: destination, onProgress: onProgress)
    try await client.run(request: request)
}

private final class UpdateHTTPDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let onProgress: @Sendable (AppUpdateDownloadProgress) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var session: URLSession?
    private var finished = false
    private var httpStatus = 0
    private var finishError: Error?
    private var lastExpected: Int64?

    init(
        destination: URL,
        onProgress: @escaping @Sendable (AppUpdateDownloadProgress) -> Void
    ) {
        self.destination = destination
        self.onProgress = onProgress
    }

    func run(request: URLRequest) async throws {
        onProgress(AppUpdateDownloadProgress(bytesReceived: 0, bytesExpected: nil))
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            lock.lock()
            self.continuation = continuation
            lock.unlock()
            let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
            self.session = session
            session.downloadTask(with: request).resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        _ = session
        _ = downloadTask
        _ = bytesWritten
        let expected = expectedByteCount(totalBytesExpectedToWrite)
        lock.lock()
        lastExpected = expected
        lock.unlock()
        onProgress(AppUpdateDownloadProgress(bytesReceived: totalBytesWritten, bytesExpected: expected))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        _ = session
        httpStatus = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        do {
            let temporary = destination.appendingPathExtension("partial")
            if FileManager.default.fileExists(atPath: temporary.path) {
                try FileManager.default.removeItem(at: temporary)
            }
            try FileManager.default.copyItem(at: location, to: temporary)
            try replaceItem(at: destination, with: temporary)
        } catch {
            finishError = AppUpdateError.network
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            resume(.failure(error is AppUpdateError ? error : AppUpdateError.network))
        } else if let finishError {
            resume(.failure(finishError))
        } else if !(200..<300).contains(httpStatus) {
            resume(.failure(AppUpdateError.network))
        } else {
            lock.lock()
            let expected = lastExpected
            lock.unlock()
            let received = (try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? NSNumber)?
                .int64Value ?? 0
            onProgress(
                AppUpdateDownloadProgress(
                    bytesReceived: received,
                    bytesExpected: expected ?? (received > 0 ? received : expected)
                )
            )
            resume(.success(()))
        }
        session.finishTasksAndInvalidate()
    }

    private func resume(_ result: Result<Void, Error>) {
        lock.lock()
        defer { lock.unlock() }
        guard !finished, let continuation else { return }
        finished = true
        self.continuation = nil
        continuation.resume(with: result)
    }
}

struct MacAppUpdateInstaller: AppUpdateInstalling {
    func unpackApp(fromZip zip: URL, into directory: URL) throws -> URL {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zip.path, directory.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw AppUpdateError.unzipFailed
        }
        let app = directory.appendingPathComponent("sirchr.app", isDirectory: true)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: app.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw AppUpdateError.unzipFailed
        }
        stripQuarantine(at: app)
        return app
    }

    func bundleIdentifier(at app: URL) throws -> String {
        guard let value = infoPlist(at: app)?["CFBundleIdentifier"] as? String, !value.isEmpty else {
            throw AppUpdateError.bundleMismatch
        }
        return value
    }

    func bundleShortVersion(at app: URL) throws -> AppVersion {
        guard let raw = infoPlist(at: app)?["CFBundleShortVersionString"] as? String,
              let version = AppVersion(string: raw) else {
            throw AppUpdateError.bundleMismatch
        }
        return version
    }

    func designatedRequirementOfRunningApp() throws -> String {
        var code: SecCode?
        let copyStatus = SecCodeCopySelf(SecCSFlags(), &code)
        guard copyStatus == errSecSuccess, let code else {
            throw AppUpdateError.signatureMismatch
        }
        var staticCode: SecStaticCode?
        let staticStatus = SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode)
        guard staticStatus == errSecSuccess, let staticCode else {
            throw AppUpdateError.signatureMismatch
        }
        var requirement: SecRequirement?
        let reqStatus = SecCodeCopyDesignatedRequirement(staticCode, SecCSFlags(), &requirement)
        guard reqStatus == errSecSuccess, let requirement else {
            throw AppUpdateError.signatureMismatch
        }
        var text: CFString?
        let textStatus = SecRequirementCopyString(requirement, SecCSFlags(), &text)
        guard textStatus == errSecSuccess, let text else {
            throw AppUpdateError.signatureMismatch
        }
        return text as String
    }

    func app(_ app: URL, satisfiesDesignatedRequirement requirement: String) throws -> Bool {
        let accepted = try AppCodeSignature.app(app, satisfiesDesignatedRequirement: requirement)
        AppUpdateLog.write(accepted ? "signature ok" : "signature mismatch")
        return accepted
    }

    func directoryIsWritable(_ directory: URL) -> Bool {
        FileManager.default.isWritableFile(atPath: directory.path)
    }

    func replaceInstalledApp(at installed: URL, with unpacked: URL) throws {
        let parent = installed.deletingLastPathComponent()
        removeUpdateStagingLeftovers(in: parent)
        let token = UUID().uuidString
        let staging = parent.appendingPathComponent(".sirchr-update-\(token).app", isDirectory: true)
        let backup = parent.appendingPathComponent(".sirchr-backup-\(token).app", isDirectory: true)
        do {
            try ditto(from: unpacked, to: staging)
            stripQuarantine(at: staging)
            let requirement = try designatedRequirementOfRunningApp()
            guard try app(staging, satisfiesDesignatedRequirement: requirement) else {
                throw AppUpdateError.signatureMismatch
            }
        } catch let error as AppUpdateError {
            clearImmutableFlags(at: staging)
            try? FileManager.default.removeItem(at: staging)
            throw error
        } catch {
            clearImmutableFlags(at: staging)
            try? FileManager.default.removeItem(at: staging)
            throw AppUpdateError.replaceFailed
        }
        do {
            try swapInstalledAppBundle(installed: installed, staging: staging, backup: backup)
        } catch let error as AppUpdateError {
            if case .restoreFailed(let backupPath) = error {
                AppUpdateLog.write("restore failed; original kept at \(backupPath)")
            }
            throw error
        }
        stripQuarantine(at: installed)
    }

    private func infoPlist(at app: URL) -> NSDictionary? {
        let url = app.appendingPathComponent("Contents/Info.plist")
        return NSDictionary(contentsOf: url)
    }

    private func ditto(from source: URL, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = [source.path, destination.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw AppUpdateError.replaceFailed
        }
    }

    private func stripQuarantine(at url: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        process.arguments = ["-dr", "com.apple.quarantine", url.path]
        try? process.run()
        process.waitUntilExit()
    }
}

@MainActor
final class AppUpdater {
    private let model: AppModel
    private var session = AppUpdateSession()
    private var lastLoggedStatus: String?
    private var task: Task<Void, Never>?

    init(model: AppModel) {
        self.model = model
    }

    func checkForUpdates() {
        guard !model.updatePhase.isBusy else { return }
        task?.cancel()
        task = Task { [weak self] in
            await self?.run()
        }
    }

    private func publish(_ mutate: (inout AppUpdateSession) -> Void) {
        mutate(&session)
        model.updatePhase = session.phase
        if let status = session.phase.statusText, status != lastLoggedStatus {
            lastLoggedStatus = status
            AppUpdateLog.write(status)
        }
    }

    private func run() async {
        session = AppUpdateSession()
        lastLoggedStatus = nil
        publish { $0.startCheck() }
        do {
            let runner = try makeRunner()
            removeUpdateStagingLeftovers(in: runner.installedAppURL.deletingLastPathComponent())
            AppUpdateLog.write("current \(runner.currentVersion)")
            if let requirement = try? MacAppUpdateInstaller().designatedRequirementOfRunningApp() {
                AppUpdateLog.write("requirement \(requirement)")
            }
            switch try await runner.check() {
            case .upToDate:
                AppUpdateLog.write("up to date")
                publish { $0.markUpToDate() }
            case .available(let offer):
                AppUpdateLog.write("available \(offer.version) asset \(offer.assetName)")
                publish { $0.startDownload() }
                let sink = UpdatePhaseSink(updater: self)
                try await runner.install(
                    offer,
                    onProgress: { progress in
                        sink.reportDownload(progress)
                    },
                    onInstalling: {
                        await sink.startInstalling()
                    }
                )
                AppUpdateLog.write("replaced \(runner.installedAppURL.path)")
                try relaunch(runner.installedAppURL)
            }
        } catch {
            let message = koreanUpdateMessage(for: error)
            publish { $0.fail(message) }
        }
    }

    private func makeRunner() throws -> AppUpdateRunner {
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension == "app" else {
            throw AppUpdateError.notAppBundle
        }
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let version = AppVersion(string: raw) else {
            throw AppUpdateError.unknownVersion
        }
        let location = AppUpdateConfig.feedLocation()
        let allowLocal: Bool
        if case .file = location {
            allowLocal = true
        } else {
            allowLocal = false
        }
        return AppUpdateRunner(
            currentVersion: version,
            installedAppURL: bundleURL,
            feed: URLSessionUpdateFeed(location: location),
            downloader: URLSessionUpdateDownloader(),
            installer: MacAppUpdateInstaller(),
            allowLocalAssetURLs: allowLocal
        )
    }

    fileprivate func applyDownload(_ progress: AppUpdateDownloadProgress) {
        publish { $0.reportDownload(progress) }
    }

    fileprivate func applyInstalling() {
        publish { $0.startInstalling() }
    }

    private func relaunch(_ app: URL) throws {
        AppUpdateLog.write("relaunching \(app.path)")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
            if let error {
                AppUpdateLog.write("relaunch failed \(error.localizedDescription)")
            }
            DispatchQueue.main.async {
                NSApp.terminate(nil)
            }
        }
    }
}

private final class UpdatePhaseSink: @unchecked Sendable {
    private weak var updater: AppUpdater?

    init(updater: AppUpdater) {
        self.updater = updater
    }

    func reportDownload(_ progress: AppUpdateDownloadProgress) {
        Task { @MainActor in
            updater?.applyDownload(progress)
        }
    }

    func startInstalling() async {
        await MainActor.run {
            updater?.applyInstalling()
        }
    }
}
