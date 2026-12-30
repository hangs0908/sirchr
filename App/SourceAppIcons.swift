import AppKit
import SirchrCore
import SwiftUI

/// Resolves clipboard source icons off the main thread and keeps them in memory.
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
        queue.async { [weak self] in
            let resolved = Self.resolve(bundleID: id)
            DispatchQueue.main.async {
                guard let self else { return }
                self.pending.remove(id)
                if ClipboardSource.iconAppPath(bundleID: id, resolvedAppPath: resolved.path) != nil,
                   let image = resolved.image {
                    image.size = NSSize(width: 20, height: 20)
                    self.icons[id] = image
                    if let name = resolved.name, !name.isEmpty {
                        self.names[id] = name
                    }
                } else {
                    self.missing.insert(id)
                    if let name = resolved.name, !name.isEmpty {
                        self.names[id] = name
                    }
                }
                self.revision += 1
            }
        }
    }

    private struct Resolved {
        var path: String?
        var name: String?
        var image: NSImage?
    }

    private static func resolve(bundleID: String) -> Resolved {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return Resolved(path: nil, name: nil, image: nil)
        }
        let path = url.path
        return Resolved(
            path: path,
            name: displayName(for: url),
            image: NSWorkspace.shared.icon(forFile: path)
        )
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
