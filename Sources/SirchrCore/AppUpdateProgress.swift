import Foundation

public struct AppUpdateDownloadProgress: Equatable, Sendable {
    public var bytesReceived: Int64
    public var bytesExpected: Int64?

    public init(bytesReceived: Int64, bytesExpected: Int64?) {
        self.bytesReceived = bytesReceived
        self.bytesExpected = bytesExpected
    }

    public var percent: Int? {
        downloadPercent(bytesReceived: bytesReceived, bytesExpected: bytesExpected)
    }
}

/// Maps transferred bytes to 0...100.
/// Unknown size (`nil` or negative) and a zero-byte total return `nil` so the
/// UI stays indeterminate instead of dividing by zero.
public func downloadPercent(bytesReceived: Int64, bytesExpected: Int64?) -> Int? {
    guard let bytesExpected, bytesExpected > 0 else {
        return nil
    }
    if bytesReceived <= 0 {
        return 0
    }
    if bytesReceived >= bytesExpected {
        return 100
    }
    let ratio = Double(bytesReceived) / Double(bytesExpected)
    return min(100, max(0, Int((ratio * 100).rounded())))
}

public struct AppUpdateSession: Equatable, Sendable {
    public private(set) var phase: AppUpdatePhase

    public init(phase: AppUpdatePhase = .idle) {
        self.phase = phase
    }

    public mutating func startCheck() {
        phase = .checking
    }

    public mutating func markUpToDate() {
        phase = .upToDate
    }

    public mutating func startDownload() {
        phase = .downloading(percent: nil)
    }

    public mutating func reportDownload(_ progress: AppUpdateDownloadProgress) {
        guard case .downloading = phase else { return }
        phase = .downloading(percent: progress.percent)
    }

    public mutating func startInstalling() {
        guard case .downloading = phase else { return }
        phase = .installing
    }

    public mutating func fail(_ message: String) {
        phase = .failed(message)
    }
}
