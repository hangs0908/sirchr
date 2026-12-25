import AppKit
import SirchrCore

enum AppIndex {
    private static let cache = AppIndexCache(
        loader: { load() },
        publish: { apps in
            DispatchQueue.main.async {
                AppModel.shared.apps = apps
            }
        }
    )

    static func start() {
        cache.refresh()
    }

    static func appsForOpen() -> [AppEntry] {
        cache.appsForOpen()
    }

    static func load() -> [AppEntry] {
        let manager = FileManager.default
        let home = manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications/Utilities", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"),
            home
        ]
        let running = NSWorkspace.shared.runningApplications.compactMap(\.bundleURL)
        let urls = AppBundleFinder.collect(roots: roots, alsoIncluding: running)
        var seen = Set<String>()
        var entries: [AppEntry] = []
        let ownPath = Bundle.main.bundlePath
        for url in urls where url.pathExtension.lowercased() == "app" {
            let path = url.standardizedFileURL.path
            guard path != ownPath, seen.insert(path).inserted else { continue }
            let resolved = AppBundleNames.resolve(
                bundleURL: url,
                preferredDisplayName: displayName(for: url)
            )
            guard !resolved.displayName.isEmpty else { continue }
            var aliases = resolved.aliases
            var finderName = FileManager.default.displayName(atPath: path)
            if finderName.lowercased().hasSuffix(".app") {
                finderName = String(finderName.dropLast(4))
            }
            if !finderName.isEmpty,
               finderName.caseInsensitiveCompare(resolved.displayName) != .orderedSame,
               !aliases.contains(where: { $0.caseInsensitiveCompare(finderName) == .orderedSame }) {
                aliases.append(finderName)
            }
            entries.append(AppEntry(name: resolved.displayName, path: path, aliases: aliases))
        }
        return entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func displayName(for url: URL) -> String {
        if let bundle = Bundle(url: url) {
            if let name = bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String, !name.isEmpty {
                return name
            }
            if let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !name.isEmpty {
                return name
            }
            if let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String, !name.isEmpty {
                return name
            }
        }
        return url.deletingPathExtension().lastPathComponent
    }
}
