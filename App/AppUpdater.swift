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
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        if url.isFileURL {
            try FileManager.default.copyItem(at: url, to: destination)
            onProgress(1)
            return
        }
        var request = URLRequest(url: url)
        request.setValue("sirchr", forHTTPHeaderField: "User-Agent")
        onProgress(0)
        let (temporary, response) = try await URLSession.shared.download(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AppUpdateError.network
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
        onProgress(1)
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
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(app as CFURL, SecCSFlags(), &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            return false
        }
        var parsed: SecRequirement?
        let parseStatus = SecRequirementCreateWithString(requirement as CFString, SecCSFlags(), &parsed)
        guard parseStatus == errSecSuccess, let parsed else {
            throw AppUpdateError.signatureMismatch
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures)
        let status = SecStaticCodeCheckValidity(staticCode, flags, parsed)
        let accepted = status == errSecSuccess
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

    private func run() async {
        model.updatePhase = .checking
        AppUpdateLog.write("checking")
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
                model.updatePhase = .upToDate
            case .available(let offer):
                AppUpdateLog.write("available \(offer.version) asset \(offer.assetName)")
                model.updatePhase = .downloading(percent: 0)
                try await runner.install(offer) { [weak model] fraction in
                    let percent = Int((fraction * 100).rounded())
                    Task { @MainActor in
                        model?.updatePhase = .downloading(percent: min(100, max(0, percent)))
                    }
                }
                model.updatePhase = .installing
                AppUpdateLog.write("signature ok")
                AppUpdateLog.write("replaced \(runner.installedAppURL.path)")
                try relaunch(runner.installedAppURL)
            }
        } catch {
            let message = koreanUpdateMessage(for: error)
            AppUpdateLog.write("failed \(message)")
            model.updatePhase = .failed(message)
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
