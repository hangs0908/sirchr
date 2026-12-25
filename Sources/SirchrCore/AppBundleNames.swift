import Foundation

/// Collects display names from an app bundle: Info.plist, localized plists, and the file name.
public enum AppBundleNames {
    public struct Resolved: Equatable, Sendable {
        public var displayName: String
        public var aliases: [String]

        public init(displayName: String, aliases: [String]) {
            self.displayName = displayName
            self.aliases = aliases
        }
    }

    public static func resolve(bundleURL: URL, preferredDisplayName: String? = nil) -> Resolved {
        let names = collectedNames(at: bundleURL)
        let display = preferredDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName: String
        if let display, !display.isEmpty {
            displayName = display
        } else if let first = names.first {
            displayName = first
        } else {
            displayName = bundleURL.deletingPathExtension().lastPathComponent
        }
        let aliases = names.filter { $0.caseInsensitiveCompare(displayName) != .orderedSame }
        return Resolved(displayName: displayName, aliases: aliases)
    }

    public static func collectedNames(at bundleURL: URL) -> [String] {
        var names: [String] = []
        func add(_ raw: String?) {
            guard let raw else { return }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { return }
            if names.contains(where: { $0.caseInsensitiveCompare(value) == .orderedSame }) { return }
            names.append(value)
        }

        add(bundleURL.deletingPathExtension().lastPathComponent)
        let infoURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        if let info = plistDictionary(at: infoURL) {
            add(info["CFBundleDisplayName"] as? String)
            add(info["CFBundleName"] as? String)
        }

        let resources = bundleURL.appendingPathComponent("Contents/Resources")
        collectLocalizedNames(in: resources, add: add)
        return names
    }

    private static func collectLocalizedNames(in resources: URL, add: (String?) -> Void) {
        collectLoctable(at: resources.appendingPathComponent("InfoPlist.loctable"), add: add)
        collectStrings(at: resources.appendingPathComponent("InfoPlist.strings"), add: add)
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: resources,
            includingPropertiesForKeys: nil
        ) else { return }
        for child in children where child.pathExtension == "lproj" {
            let localization = child.deletingPathExtension().lastPathComponent
            guard isKoreanOrEnglish(localization) else { continue }
            collectStrings(at: child.appendingPathComponent("InfoPlist.strings"), add: add)
            collectLoctable(at: child.appendingPathComponent("InfoPlist.loctable"), add: add)
        }
    }

    private static func isKoreanOrEnglish(_ code: String) -> Bool {
        let lowered = code.lowercased()
        return lowered == "base"
            || lowered == "ko" || lowered.hasPrefix("ko_") || lowered.hasPrefix("ko-")
            || lowered == "en" || lowered.hasPrefix("en_") || lowered.hasPrefix("en-")
    }

    private static func collectLoctable(at url: URL, add: (String?) -> Void) {
        guard let table = plistDictionary(at: url) else { return }
        for (languageCode, value) in table {
            guard isKoreanOrEnglish(languageCode), let language = value as? [String: Any] else { continue }
            add(language["CFBundleDisplayName"] as? String)
            add(language["CFBundleName"] as? String)
        }
    }

    private static func collectStrings(at url: URL, add: (String?) -> Void) {
        guard let table = plistDictionary(at: url) else { return }
        add(table["CFBundleDisplayName"] as? String)
        add(table["CFBundleName"] as? String)
    }

    private static func plistDictionary(at url: URL) -> [String: Any]? {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        else { return nil }
        return object as? [String: Any]
    }
}
