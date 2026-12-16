import AppKit
import SirchrCore

enum AppIndex {
    static func load() -> [AppEntry] {
        let manager = FileManager.default
        var urls: [URL] = []
        let home = manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications/Utilities", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"),
            home
        ]
        for root in roots {
            collectApps(at: root, into: &urls, depth: root.pathExtension == "app" ? 1 : 0)
        }
        for app in NSWorkspace.shared.runningApplications {
            if let url = app.bundleURL { urls.append(url) }
        }
        var seen = Set<String>()
        var entries: [AppEntry] = []
        let ownPath = Bundle.main.bundlePath
        for url in urls where url.pathExtension == "app" {
            let path = url.standardizedFileURL.path
            guard path != ownPath, seen.insert(path).inserted else { continue }
            let name = displayName(for: url)
            guard !name.isEmpty else { continue }
            entries.append(AppEntry(name: name, path: path))
        }
        return entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func collectApps(at url: URL, into urls: inout [URL], depth: Int) {
        if url.pathExtension == "app" {
            urls.append(url)
            return
        }
        guard depth < 2 else { return }
        let children = (try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        for child in children {
            collectApps(at: child, into: &urls, depth: depth + 1)
        }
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
