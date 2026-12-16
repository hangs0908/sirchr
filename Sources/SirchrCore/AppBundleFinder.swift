import Foundation

public struct AppDirectoryEntry: Equatable {
    public var name: String
    public var pathExtension: String
    public var isDirectory: Bool
    public var isSymbolicLink: Bool
    public var isHidden: Bool

    public init(
        name: String,
        pathExtension: String,
        isDirectory: Bool,
        isSymbolicLink: Bool,
        isHidden: Bool
    ) {
        self.name = name
        self.pathExtension = pathExtension
        self.isDirectory = isDirectory
        self.isSymbolicLink = isSymbolicLink
        self.isHidden = isHidden
    }
}

public enum AppDirectoryDecision: Equatable {
    case application
    case descend
    case skip
}

public enum AppDirectoryRules {
    public static func decision(for entry: AppDirectoryEntry) -> AppDirectoryDecision {
        if entry.name.hasPrefix(".") { return .skip }
        if entry.pathExtension.lowercased() == "app" { return .application }
        if entry.isSymbolicLink { return .skip }
        if entry.isDirectory { return .descend }
        return .skip
    }
}

public enum AppBundleFinder {
    public static func collect(roots: [URL], alsoIncluding applicationURLs: [URL] = []) -> [URL] {
        collect(
            roots: roots,
            alsoIncluding: applicationURLs,
            children: listChildren,
            describe: describe
        )
    }

    static func collect(
        roots: [URL],
        alsoIncluding applicationURLs: [URL] = [],
        children: @escaping (URL) -> [URL],
        describe: @escaping (URL) -> AppDirectoryEntry
    ) -> [URL] {
        var found: [URL] = []
        var seen = Set<String>()
        let listing = Listing(children: children, describe: describe)
        for root in roots {
            let depth = root.pathExtension.lowercased() == "app" ? 1 : 0
            walk(root, depth: depth, into: &found, seen: &seen, listing: listing)
        }
        for url in applicationURLs where url.pathExtension.lowercased() == "app" {
            append(url, into: &found, seen: &seen)
        }
        return found
    }

    private struct Listing {
        var children: (URL) -> [URL]
        var describe: (URL) -> AppDirectoryEntry
    }

    private static func walk(
        _ url: URL,
        depth: Int,
        into found: inout [URL],
        seen: inout Set<String>,
        listing: Listing
    ) {
        switch AppDirectoryRules.decision(for: listing.describe(url)) {
        case .application:
            append(url, into: &found, seen: &seen)
        case .descend:
            guard depth < 2 else { return }
            for child in listing.children(url) {
                walk(child, depth: depth + 1, into: &found, seen: &seen, listing: listing)
            }
        case .skip:
            break
        }
    }

    private static func append(_ url: URL, into found: inout [URL], seen: inout Set<String>) {
        let identity = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard seen.insert(identity).inserted else { return }
        found.append(url)
    }

    // Safari.app is a hidden symlink. skipsHiddenFiles would drop it.
    private static func listChildren(_ url: URL) -> [URL] {
        let options: FileManager.DirectoryEnumerationOptions = []
        return (try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: nil,
            options: options
        )) ?? []
    }

    private static func describe(_ url: URL) -> AppDirectoryEntry {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isHiddenKey]
        let values = try? url.resourceValues(forKeys: keys)
        let isLink = values?.isSymbolicLink
            ?? ((try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil)
        let isDirectory = values?.isDirectory ?? directoryFallback(url)
        let isHidden = values?.isHidden ?? url.lastPathComponent.hasPrefix(".")
        return AppDirectoryEntry(
            name: url.lastPathComponent,
            pathExtension: url.pathExtension,
            isDirectory: isDirectory,
            isSymbolicLink: isLink,
            isHidden: isHidden
        )
    }

    private static func directoryFallback(_ url: URL) -> Bool {
        var flag = ObjCBool(false)
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &flag) else { return false }
        return flag.boolValue
    }
}
