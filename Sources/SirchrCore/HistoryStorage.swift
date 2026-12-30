import Foundation

enum HistoryStorage {
    static let directoryPermissions = 0o700
    static let filePermissions = 0o600

    static func isStoredImageFileName(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        guard !name.contains("/"), !name.contains("\\"), !name.contains(":") else { return false }
        guard name != ".", name != "..", !name.contains("..") else { return false }
        guard name.hasSuffix(".bin") else { return false }
        let stem = String(name.dropLast(4))
        guard stem.count == 36, let uuid = UUID(uuidString: stem) else { return false }
        return uuid.uuidString.caseInsensitiveCompare(stem) == .orderedSame
    }

    static func imageFileName(for id: UUID) -> String {
        "\(id.uuidString).bin"
    }

    static func prepareDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        restrictDirectory(url)
    }

    static func restrictDirectory(_ url: URL) {
        applyPermissions(directoryPermissions, to: url)
    }

    static func restrictFile(_ url: URL) {
        applyPermissions(filePermissions, to: url)
    }

    /// Image bytes only. `history.json` is written by `HistoryIndexWriter`.
    static func writeImage(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
        restrictFile(url)
    }

    static func repair(directory: URL, imagesDirectory: URL, indexURL: URL) {
        restrictDirectory(directory)
        restrictDirectory(imagesDirectory)
        restrictFile(indexURL)
        restrictUnreadableIndexes(in: directory)
        restrictImageFiles(in: imagesDirectory)
    }

    static func restrictUnreadableIndexes(in directory: URL) {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: directory.path) else { return }
        for name in names where name == "history.json.unreadable" || name.hasPrefix("history.json.unreadable-") {
            restrictFile(directory.appendingPathComponent(name))
        }
    }

    private static func restrictImageFiles(in imagesDirectory: URL) {
        let manager = FileManager.default
        guard let items = try? manager.contentsOfDirectory(
            at: imagesDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: []
        ) else { return }
        for item in items {
            let values = try? item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values?.isSymbolicLink != true, values?.isRegularFile == true else { continue }
            restrictFile(item)
        }
    }

    private static func applyPermissions(_ mode: Int, to url: URL) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: url.path) else { return }
        try? manager.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }
}
