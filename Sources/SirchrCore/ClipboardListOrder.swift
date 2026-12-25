import Foundation

public enum ClipboardListOrder {
    /// Pinned items first, most recently pinned at the top. Unpinned items stay newest-copy first.
    public static func ordered(_ records: [ClipboardRecord]) -> [ClipboardRecord] {
        let pinned = records.filter(\.pinned).sorted(by: pinnedBefore)
        let unpinned = records.filter { !$0.pinned }.sorted { $0.copiedAt > $1.copiedAt }
        return pinned + unpinned
    }

    public static func showsDivider(in records: [ClipboardRecord]) -> Bool {
        records.contains(where: \.pinned) && records.contains { !$0.pinned }
    }

    public static func showsDivider(before hit: SearchHit, previous: SearchHit?) -> Bool {
        guard case .clipboard(let record) = hit, !record.pinned else { return false }
        guard case .clipboard(let previousRecord) = previous else { return false }
        return previousRecord.pinned
    }

    private static func pinnedBefore(_ lhs: ClipboardRecord, _ rhs: ClipboardRecord) -> Bool {
        let left = lhs.pinnedAt ?? lhs.copiedAt
        let right = rhs.pinnedAt ?? rhs.copiedAt
        if left != right { return left > right }
        return lhs.copiedAt > rhs.copiedAt
    }
}
