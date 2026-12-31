import Foundation

/// One frontmost-app reading. Name and bundle id always come from the same snapshot.
public struct ClipboardSourceApp: Equatable, Sendable {
    public var name: String?
    public var bundleID: String?

    public init(name: String?, bundleID: String?) {
        self.name = ClipboardSource.normalizedName(name)
        self.bundleID = ClipboardSource.normalizedBundleID(bundleID)
    }
}

public enum ClipboardSource {
    public static func normalizedBundleID(_ value: String?) -> String? {
        normalizedName(value)
    }

    public static func normalizedName(_ value: String?) -> String? {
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

    /// One ingest reads the frontmost app once. Text, image, and file copies share that snapshot.
    public static func ingestSource(
        readingFrontmost: () -> ClipboardSourceApp?,
        ownBundleIDs: Set<String>,
        previousLastForeign: ClipboardSourceApp?
    ) -> (source: ClipboardSourceApp?, lastForeign: ClipboardSourceApp?) {
        let frontmost = readingFrontmost()
        let lastForeign = updatedLastForeign(
            frontmost: frontmost,
            ownBundleIDs: ownBundleIDs,
            previous: previousLastForeign
        )
        let source = recordedSource(
            frontmost: frontmost,
            ownBundleIDs: ownBundleIDs,
            lastForeign: lastForeign
        )
        return (source, lastForeign)
    }

    /// Reads the frontmost app once, then decides the source from that single snapshot.
    public static func recordedSource(
        readingFrontmost: () -> ClipboardSourceApp?,
        ownBundleIDs: Set<String>,
        lastForeign: ClipboardSourceApp?
    ) -> ClipboardSourceApp? {
        recordedSource(
            frontmost: readingFrontmost(),
            ownBundleIDs: ownBundleIDs,
            lastForeign: lastForeign
        )
    }

    /// Source for a copy. A foreign frontmost app is used as-is. sirchr itself keeps the last other app.
    public static func recordedSource(
        frontmost: ClipboardSourceApp?,
        ownBundleIDs: Set<String>,
        lastForeign: ClipboardSourceApp?
    ) -> ClipboardSourceApp? {
        if let frontmost, let bundleID = frontmost.bundleID, !ownBundleIDs.contains(bundleID) {
            return frontmost
        }
        guard let lastForeign, lastForeign.bundleID != nil || lastForeign.name != nil else { return nil }
        return lastForeign
    }

    /// Remembers a foreign frontmost app. sirchr itself does not replace the last other app.
    public static func updatedLastForeign(
        frontmost: ClipboardSourceApp?,
        ownBundleIDs: Set<String>,
        previous: ClipboardSourceApp?
    ) -> ClipboardSourceApp? {
        guard let frontmost, let bundleID = frontmost.bundleID, !ownBundleIDs.contains(bundleID) else {
            return previous
        }
        return frontmost
    }

    /// Bundle id to store for a copy. sirchr itself keeps the last other app.
    public static func recordedBundleID(
        frontmostBundleID: String?,
        ownBundleIDs: Set<String>,
        lastForeignBundleID: String?
    ) -> String? {
        recordedSource(
            frontmost: ClipboardSourceApp(name: nil, bundleID: frontmostBundleID),
            ownBundleIDs: ownBundleIDs,
            lastForeign: ClipboardSourceApp(name: nil, bundleID: lastForeignBundleID)
        )?.bundleID
    }
}
