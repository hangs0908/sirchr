import Foundation

public enum AppUpdateError: Error, Equatable, Sendable {
    case network
    case noRelease
    case invalidRelease
    case noAsset
    case unzipFailed
    case bundleMismatch
    case signatureMismatch
    case noWritePermission
    case replaceFailed
    case restoreFailed(backupPath: String)
    case notAppBundle
    case unknownVersion

    public var koreanMessage: String {
        switch self {
        case .network:
            return "네트워크에 연결하지 못했어요. 연결을 확인한 뒤 다시 시도해 주세요."
        case .noRelease:
            return "최신 버전 정보를 가져오지 못했어요."
        case .invalidRelease:
            return "최신 버전 정보를 읽지 못했어요."
        case .noAsset:
            return "업데이트 파일을 찾지 못했어요."
        case .unzipFailed:
            return "업데이트 파일의 압축을 풀지 못했어요."
        case .bundleMismatch:
            return "받은 앱이 이 업데이트와 맞지 않아 설치하지 않았어요."
        case .signatureMismatch:
            return "받은 앱의 서명이 지금 앱과 달라서 설치하지 않았어요."
        case .noWritePermission:
            return "앱이 있는 폴더에 쓸 수 없어요. 폴더 권한을 확인해 주세요."
        case .replaceFailed:
            return "앱을 새 버전으로 바꾸지 못했어요."
        case .restoreFailed(let backupPath):
            return "앱을 새 버전으로 바꾸지 못했어요. 원래 앱은 \(backupPath)에 남아 있어요."
        case .notAppBundle:
            return "앱 번들에서 실행해야 업데이트할 수 있어요."
        case .unknownVersion:
            return "현재 버전을 알 수 없어요."
        }
    }
}

public struct GitHubReleaseAsset: Equatable, Sendable {
    public var name: String
    public var downloadURL: URL

    public init(name: String, downloadURL: URL) {
        self.name = name
        self.downloadURL = downloadURL
    }
}

public struct GitHubRelease: Equatable, Sendable {
    public var tagName: String
    public var assets: [GitHubReleaseAsset]

    public init(tagName: String, assets: [GitHubReleaseAsset]) {
        self.tagName = tagName
        self.assets = assets
    }
}

public struct AppUpdateOffer: Equatable, Sendable {
    public var version: AppVersion
    public var assetName: String
    public var downloadURL: URL

    public init(version: AppVersion, assetName: String, downloadURL: URL) {
        self.version = version
        self.assetName = assetName
        self.downloadURL = downloadURL
    }
}

public enum AppUpdateCheckOutcome: Equatable, Sendable {
    case upToDate
    case available(AppUpdateOffer)
}

public enum AppUpdatePhase: Equatable, Sendable {
    case idle
    case checking
    case upToDate
    case downloading(percent: Int?)
    case installing
    case failed(String)

    public var isBusy: Bool {
        switch self {
        case .checking, .downloading, .installing:
            return true
        case .idle, .upToDate, .failed:
            return false
        }
    }

    public var statusText: String? {
        switch self {
        case .idle:
            return nil
        case .checking:
            return "확인하는 중…"
        case .upToDate:
            return "최신 버전입니다"
        case .downloading(let percent):
            if let percent {
                return "다운로드하는 중… \(percent)%"
            }
            return "다운로드하는 중…"
        case .installing:
            return "설치하는 중…"
        case .failed(let message):
            return message
        }
    }
}

public enum AppUpdateFeedLocation: Equatable, Sendable {
    case remote(URL)
    case file(URL)
}

public protocol AppUpdateFeed: Sendable {
    func latestReleaseJSON() async throws -> Data
}

public protocol AppUpdateDownloading: Sendable {
    func download(
        from url: URL,
        to destination: URL,
        onProgress: @escaping @Sendable (AppUpdateDownloadProgress) -> Void
    ) async throws
}

public protocol AppUpdateInstalling: Sendable {
    func unpackApp(fromZip zip: URL, into directory: URL) throws -> URL
    func bundleIdentifier(at app: URL) throws -> String
    func bundleShortVersion(at app: URL) throws -> AppVersion
    func designatedRequirementOfRunningApp() throws -> String
    func app(_ app: URL, satisfiesDesignatedRequirement requirement: String) throws -> Bool
    func directoryIsWritable(_ directory: URL) -> Bool
    func replaceInstalledApp(at installed: URL, with unpacked: URL) throws
}

public enum AppUpdateConfig {
    public static let githubLatestReleaseURL = URL(
        string: "https://api.github.com/repos/hangs0908/sirchr/releases/latest"
    )!
    public static let allowedDownloadPrefix = "https://github.com/hangs0908/sirchr/releases/download/"
    public static let expectedBundleIdentifier = "com.sirchr.app"
    public static let feedEnvironmentKey = "SIRCHR_UPDATE_FEED_URL"
    public static let logEnvironmentKey = "SIRCHR_UPDATE_LOG"

    public static func feedLocation(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> AppUpdateFeedLocation {
        guard let raw = environment[feedEnvironmentKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return .remote(githubLatestReleaseURL)
        }
        if raw.hasPrefix("file:"), let url = URL(string: raw), url.isFileURL {
            return .file(url)
        }
        if raw.hasPrefix("http://") || raw.hasPrefix("https://"), let url = URL(string: raw) {
            return .remote(url)
        }
        return .file(URL(fileURLWithPath: raw))
    }
}

public func isAllowedUpdateDownloadURL(_ url: URL, allowLocalFile: Bool) -> Bool {
    if allowLocalFile, url.isFileURL {
        return true
    }
    guard url.scheme?.lowercased() == "https",
          url.host?.lowercased() == "github.com" else {
        return false
    }
    let prefix = "/hangs0908/sirchr/releases/download/"
    return url.path.hasPrefix(prefix) && url.path.count > prefix.count
}

public func parseGitHubRelease(_ data: Data, allowLocalFile: Bool = false) throws -> GitHubRelease {
    let decoded: ReleaseDTO
    do {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoded = try decoder.decode(ReleaseDTO.self, from: data)
    } catch {
        throw AppUpdateError.invalidRelease
    }
    let tag = decoded.tagName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !tag.isEmpty else { throw AppUpdateError.invalidRelease }
    let assets = decoded.assets.compactMap { asset -> GitHubReleaseAsset? in
        let name = asset.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty,
              let rawURL = asset.browserDownloadUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawURL.isEmpty,
              let url = URL(string: rawURL),
              isAllowedUpdateDownloadURL(url, allowLocalFile: allowLocalFile) else {
            return nil
        }
        return GitHubReleaseAsset(name: name, downloadURL: url)
    }
    return GitHubRelease(tagName: tag, assets: assets)
}

public func releaseVersion(from release: GitHubRelease) throws -> AppVersion {
    guard let version = AppVersion(string: release.tagName) else {
        throw AppUpdateError.invalidRelease
    }
    return version
}

public func expectedUpdateAssetName(for version: AppVersion) -> String {
    "sirchr-\(version.description).zip"
}

public func selectUpdateAsset(from release: GitHubRelease) throws -> AppUpdateOffer {
    let version = try releaseVersion(from: release)
    let expected = expectedUpdateAssetName(for: version)
    guard let asset = release.assets.first(where: { $0.name == expected }) else {
        throw AppUpdateError.noAsset
    }
    return AppUpdateOffer(version: version, assetName: asset.name, downloadURL: asset.downloadURL)
}

public func evaluateUpdate(current: AppVersion, release: GitHubRelease) throws -> AppUpdateCheckOutcome {
    let version = try releaseVersion(from: release)
    if version <= current {
        return .upToDate
    }
    let offer = try selectUpdateAsset(from: release)
    return .available(offer)
}

public func koreanUpdateMessage(for error: Error) -> String {
    if let update = error as? AppUpdateError {
        return update.koreanMessage
    }
    return AppUpdateError.network.koreanMessage
}

public struct AppUpdateRunner: Sendable {
    public var currentVersion: AppVersion
    public var expectedBundleIdentifier: String
    public var installedAppURL: URL
    public var feed: any AppUpdateFeed
    public var downloader: any AppUpdateDownloading
    public var installer: any AppUpdateInstalling
    public var allowLocalAssetURLs: Bool

    public init(
        currentVersion: AppVersion,
        expectedBundleIdentifier: String = AppUpdateConfig.expectedBundleIdentifier,
        installedAppURL: URL,
        feed: any AppUpdateFeed,
        downloader: any AppUpdateDownloading,
        installer: any AppUpdateInstalling,
        allowLocalAssetURLs: Bool = false
    ) {
        self.currentVersion = currentVersion
        self.expectedBundleIdentifier = expectedBundleIdentifier
        self.installedAppURL = installedAppURL
        self.feed = feed
        self.downloader = downloader
        self.installer = installer
        self.allowLocalAssetURLs = allowLocalAssetURLs
    }

    public func check() async throws -> AppUpdateCheckOutcome {
        let data: Data
        do {
            data = try await feed.latestReleaseJSON()
        } catch let error as AppUpdateError {
            throw error
        } catch {
            throw AppUpdateError.network
        }
        let release = try parseGitHubRelease(data, allowLocalFile: allowLocalAssetURLs)
        return try evaluateUpdate(current: currentVersion, release: release)
    }

    public func install(
        _ offer: AppUpdateOffer,
        onProgress: @escaping @Sendable (AppUpdateDownloadProgress) -> Void = { _ in },
        onInstalling: @escaping @Sendable () async -> Void = {}
    ) async throws {
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-update-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let zip = work.appendingPathComponent(offer.assetName)
        do {
            try await downloader.download(from: offer.downloadURL, to: zip, onProgress: onProgress)
        } catch let error as AppUpdateError {
            throw error
        } catch {
            throw AppUpdateError.network
        }

        await onInstalling()

        let unpacked: URL
        do {
            unpacked = try installer.unpackApp(fromZip: zip, into: work)
        } catch let error as AppUpdateError {
            throw error
        } catch {
            throw AppUpdateError.unzipFailed
        }

        try verifyUnpackedApp(unpacked, offer: offer)
        try replaceIfWritable(with: unpacked)
    }

    private func verifyUnpackedApp(_ unpacked: URL, offer: AppUpdateOffer) throws {
        let identifier: String
        let version: AppVersion
        do {
            identifier = try installer.bundleIdentifier(at: unpacked)
            version = try installer.bundleShortVersion(at: unpacked)
        } catch {
            throw AppUpdateError.bundleMismatch
        }
        guard identifier == expectedBundleIdentifier, version == offer.version else {
            throw AppUpdateError.bundleMismatch
        }

        let requirement: String
        do {
            requirement = try installer.designatedRequirementOfRunningApp()
        } catch {
            throw AppUpdateError.signatureMismatch
        }
        let accepted: Bool
        do {
            accepted = try installer.app(unpacked, satisfiesDesignatedRequirement: requirement)
        } catch {
            throw AppUpdateError.signatureMismatch
        }
        guard accepted else {
            throw AppUpdateError.signatureMismatch
        }
    }

    private func replaceIfWritable(with unpacked: URL) throws {
        let parent = installedAppURL.deletingLastPathComponent()
        guard installer.directoryIsWritable(parent) else {
            throw AppUpdateError.noWritePermission
        }
        do {
            try installer.replaceInstalledApp(at: installedAppURL, with: unpacked)
        } catch let error as AppUpdateError {
            throw error
        } catch {
            throw AppUpdateError.replaceFailed
        }
    }
}

private struct ReleaseDTO: Decodable {
    var tagName: String
    var assets: [AssetDTO]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tagName = try container.decode(String.self, forKey: .tagName)
        assets = try container.decodeIfPresent([AssetDTO].self, forKey: .assets) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case tagName
        case assets
    }
}

private struct AssetDTO: Decodable {
    var name: String
    var browserDownloadUrl: String?
}
