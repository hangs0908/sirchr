import AppKit
import SirchrCore
import SwiftUI

/// Path and display name only. The icon image is created later on the main actor.
struct SourceAppLookupResult: Sendable {
    var path: String?
    var name: String?
}

enum SourceAppLookup {
    static func resolve(bundleID: String) -> SourceAppLookupResult {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return SourceAppLookupResult(path: nil, name: nil)
        }
        return SourceAppLookupResult(path: url.path, name: displayName(for: url))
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
        var name = FileManager.default.displayName(atPath: url.path)
        if name.lowercased().hasSuffix(".app") {
            name = String(name.dropLast(4))
        }
        return name
    }
}

/// Resolves clipboard source icons off the main thread and keeps them in memory.
@MainActor
final class SourceAppIcons: ObservableObject {
    static let shared = SourceAppIcons()

    @Published private(set) var revision = 0

    private let queue = DispatchQueue(label: "sirchr.source-icons", qos: .userInitiated)
    private var icons: [String: NSImage] = [:]
    private var names: [String: String] = [:]
    private var missing: Set<String> = []
    private var pending: Set<String> = []

    func prefetch(_ bundleIDs: [String?]) {
        for bundleID in bundleIDs {
            request(bundleID)
        }
    }

    func icon(for bundleID: String?) -> NSImage? {
        guard let id = ClipboardSource.normalizedBundleID(bundleID) else { return nil }
        if let icon = icons[id] { return icon }
        request(id)
        return nil
    }

    func displayName(bundleID: String?, fallback: String?) -> String? {
        if let id = ClipboardSource.normalizedBundleID(bundleID) {
            if let name = names[id], !name.isEmpty { return name }
            request(id)
            if missing.contains(id) {
                return fallbackName(fallback)
            }
            if let name = names[id], !name.isEmpty { return name }
        }
        return fallbackName(fallback)
    }

    private func fallbackName(_ fallback: String?) -> String? {
        guard let fallback else { return nil }
        let trimmed = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func request(_ bundleID: String?) {
        guard let id = ClipboardSource.normalizedBundleID(bundleID) else { return }
        if icons[id] != nil || missing.contains(id) || pending.contains(id) { return }
        pending.insert(id)
        queue.async {
            let resolved = SourceAppLookup.resolve(bundleID: id)
            DispatchQueue.main.async {
                SourceAppIcons.shared.apply(bundleID: id, resolved: resolved)
            }
        }
    }

    private func apply(bundleID id: String, resolved: SourceAppLookupResult) {
        pending.remove(id)
        if let path = ClipboardSource.iconAppPath(bundleID: id, resolvedAppPath: resolved.path) {
            let image = NSWorkspace.shared.icon(forFile: path)
            image.size = NSSize(width: 20, height: 20)
            icons[id] = image
            if let name = resolved.name, !name.isEmpty {
                names[id] = name
            }
        } else {
            missing.insert(id)
            if let name = resolved.name, !name.isEmpty {
                names[id] = name
            }
        }
        revision += 1
    }
}

struct ClipboardSourceIcon: View {
    var bundleID: String?
    var selected: Bool
    var onSelection: Color
    var secondary: Color
    @ObservedObject var icons = SourceAppIcons.shared

    var body: some View {
        Group {
            if let image = icons.icon(for: bundleID) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "app")
                    .font(.system(size: 13))
                    .foregroundStyle(selected ? onSelection : secondary)
            }
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
        .id(icons.revision)
    }
}
