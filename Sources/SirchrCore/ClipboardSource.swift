import Foundation

public enum ClipboardSource {
    public static func normalizedBundleID(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// App path for the row icon. Missing source or a missing app returns nil so the default icon is used.
    public static func iconAppPath(bundleID: String?, resolvedAppPath: String?) -> String? {
        guard normalizedBundleID(bundleID) != nil else { return nil }
        guard let path = resolvedAppPath?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else {
            return nil
        }
        return path
    }

    /// Bundle id to store for a copy. sirchr itself keeps the last other app.
    public static func recordedBundleID(
        frontmostBundleID: String?,
        ownBundleIDs: Set<String>,
        lastForeignBundleID: String?
    ) -> String? {
        if let frontmost = normalizedBundleID(frontmostBundleID), !ownBundleIDs.contains(frontmost) {
            return frontmost
        }
        return normalizedBundleID(lastForeignBundleID)
    }
}
