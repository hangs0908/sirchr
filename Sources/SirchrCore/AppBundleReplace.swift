import Foundation

public func removeUpdateStagingLeftovers(
    in directory: URL,
    fileManager: FileManager = .default
) {
    guard let items = try? fileManager.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: nil
    ) else {
        return
    }
    for item in items {
        let name = item.lastPathComponent
        guard name.hasPrefix(".sirchr-update-"), name.hasSuffix(".app") else { continue }
        clearImmutableFlags(at: item)
        try? fileManager.removeItem(at: item)
    }
}

public func swapInstalledAppBundle(
    installed: URL,
    staging: URL,
    backup: URL,
    moveItem: (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) },
    removeItem: (URL) throws -> Void = { url in
        clearImmutableFlags(at: url)
        try FileManager.default.removeItem(at: url)
    },
    itemExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
) throws {
    do {
        try moveItem(installed, backup)
    } catch {
        try? removeItem(staging)
        throw AppUpdateError.replaceFailed
    }

    do {
        try moveItem(staging, installed)
    } catch {
        do {
            try moveItem(backup, installed)
        } catch {
            try? removeItem(staging)
            throw AppUpdateError.restoreFailed(backupPath: backup.path)
        }
        try? removeItem(staging)
        throw AppUpdateError.replaceFailed
    }

    if itemExists(backup) {
        try? removeItem(backup)
    }
    try? removeItem(staging)
}

public func clearImmutableFlags(at url: URL) {
    #if os(macOS)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/chflags")
    process.arguments = ["-R", "nouchg", url.path]
    try? process.run()
    process.waitUntilExit()
    #else
    _ = url
    #endif
}
