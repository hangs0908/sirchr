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

    enum WriteError: Error, Equatable {
        case invalidImageIdentifier
    }

    static func imagesDirectory(in baseDirectory: URL) -> URL {
        baseDirectory.appendingPathComponent("images", isDirectory: true)
    }

    /// Writes only `<base>/images/<uuid>.bin`. The caller cannot choose another folder.
    static func writeImage(_ data: Data, id: String, baseDirectory: URL) throws {
        guard isSafeImageIdentifier(id) else {
            throw WriteError.invalidImageIdentifier
        }
        let imagesDirectory = imagesDirectory(in: baseDirectory)
        let name = imageFileName(for: try imageID(id))
        guard isStoredImageFileName(name) else {
            throw WriteError.invalidImageIdentifier
        }
        let url = imagesDirectory.appendingPathComponent(name)
        let imagesPath = imagesDirectory.standardizedFileURL.path
        let filePath = url.standardizedFileURL.path
        let prefix = imagesPath.hasSuffix("/") ? imagesPath : imagesPath + "/"
        guard filePath.hasPrefix(prefix) else {
            throw WriteError.invalidImageIdentifier
        }
        try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        restrictFile(url)
    }

    static func isSafeImageIdentifier(_ id: String) -> Bool {
        guard !id.isEmpty else { return false }
        guard !id.contains("/"), !id.contains("\\"), !id.contains(":"), !id.contains("..") else { return false }
        return UUID(uuidString: id) != nil
    }

    private static func imageID(_ id: String) throws -> UUID {
        guard let uuid = UUID(uuidString: id) else {
            throw WriteError.invalidImageIdentifier
        }
        return uuid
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
