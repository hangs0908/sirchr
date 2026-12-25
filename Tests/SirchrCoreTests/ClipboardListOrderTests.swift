import XCTest
@testable import SirchrCore

final class ClipboardListOrderTests: XCTestCase {
    func testPinnedItemsComeBeforeUnpinnedRegardlessOfCopyTime() {
        let olderPinned = record("오래된 고정", copied: 10, pinned: true, pinnedAt: 40)
        let newerUnpinned = record("새 복사", copied: 30)
        let ordered = ClipboardListOrder.ordered([newerUnpinned, olderPinned])
        XCTAssertEqual(ordered.map(\.text), ["오래된 고정", "새 복사"])
    }

    func testPinnedItemsOrderByMostRecentPinFirst() {
        let firstPin = record("먼저 고정", copied: 30, pinned: true, pinnedAt: 40)
        let secondPin = record("나중에 고정", copied: 10, pinned: true, pinnedAt: 50)
        let ordered = ClipboardListOrder.ordered([firstPin, secondPin])
        XCTAssertEqual(ordered.map(\.text), ["나중에 고정", "먼저 고정"])
    }

    func testUnpinnedItemsStayNewestCopyFirst() {
        let older = record("이전 복사", copied: 10)
        let newer = record("최근 복사", copied: 20)
        let ordered = ClipboardListOrder.ordered([older, newer])
        XCTAssertEqual(ordered.map(\.text), ["최근 복사", "이전 복사"])
    }

    func testUnpinReturnsItemToCopyTimePosition() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sirchr-order-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try ClipboardHistoryStore(directory: directory)
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try store.addText("가장 오래됨", sourceApp: "메모", at: base)
        let middle = try store.addText("중간", sourceApp: "메모", at: base.addingTimeInterval(10))
        _ = try store.addText("가장 최근", sourceApp: "메모", at: base.addingTimeInterval(20))

        try store.setPinned(true, id: middle.id, at: base.addingTimeInterval(30))
        XCTAssertEqual(
            ClipboardListOrder.ordered(store.records).map(\.text),
            ["중간", "가장 최근", "가장 오래됨"]
        )

        try store.setPinned(false, id: middle.id)
        XCTAssertEqual(
            ClipboardListOrder.ordered(store.records).map(\.text),
            ["가장 최근", "중간", "가장 오래됨"]
        )
    }

    func testPinnedItemsWithMissingPinnedAtSortByCopiedAt() {
        var older = record("오래된 복사", copied: 10, pinned: true, pinnedAt: 40)
        var newer = record("최근 복사", copied: 30, pinned: true, pinnedAt: 5)
        older.pinnedAt = nil
        newer.pinnedAt = nil
        let ordered = ClipboardListOrder.ordered([older, newer])
        XCTAssertEqual(ordered.map(\.text), ["최근 복사", "오래된 복사"])
    }

    func testMissingPinnedAtFallsBackToCopiedAtRatherThanDistantPast() {
        var missing = record("복사 시각으로 고정", copied: 40, pinned: true, pinnedAt: 1)
        missing.pinnedAt = nil
        let explicit = record("명시된 고정 시각", copied: 10, pinned: true, pinnedAt: 20)
        let ordered = ClipboardListOrder.ordered([explicit, missing])
        XCTAssertEqual(ordered.map(\.text), ["복사 시각으로 고정", "명시된 고정 시각"])
    }

    func testSearchPutsPinnedMatchesFirstThenUnpinnedNewestFirst() {
        let pinnedOldCopy = record("디 고정 오래됨", copied: 10, pinned: true, pinnedAt: 40)
        let pinnedNewPin = record("디 고정 최근", copied: 5, pinned: true, pinnedAt: 50)
        let unpinnedNew = record("디 일반 최근", copied: 30)
        let unpinnedOld = record("디 일반 오래됨", copied: 20)
        let result = SearchEngine.search(
            query: "디",
            scope: .clipboard,
            clipboard: [unpinnedNew, pinnedOldCopy, unpinnedOld, pinnedNewPin],
            apps: [],
            settings: []
        )
        XCTAssertEqual(result.hits.map(\.title), [
            "디 고정 최근",
            "디 고정 오래됨",
            "디 일반 최근",
            "디 일반 오래됨"
        ])
    }

    func testEmptyQueryListUsesTheSamePinnedOrder() {
        let pinned = record("고정", copied: 10, pinned: true, pinnedAt: 40)
        let newest = record("최근", copied: 30)
        let result = SearchEngine.search(
            query: "",
            scope: .all,
            clipboard: [newest, pinned],
            apps: [],
            settings: []
        )
        XCTAssertEqual(result.hits.map(\.title), ["고정", "최근"])
    }

    func testDividerAppearsOnlyBeforeTheFirstUnpinnedClipboardRow() {
        let pinned = SearchHit.clipboard(record("고정", copied: 10, pinned: true, pinnedAt: 40))
        let unpinned = SearchHit.clipboard(record("일반", copied: 20))
        let anotherUnpinned = SearchHit.clipboard(record("다음 일반", copied: 15))
        let app = SearchHit.app(AppEntry(name: "Safari", path: "/Applications/Safari.app"))

        XCTAssertTrue(ClipboardListOrder.showsDivider(before: unpinned, previous: pinned))
        XCTAssertFalse(ClipboardListOrder.showsDivider(before: unpinned, previous: nil))
        XCTAssertFalse(ClipboardListOrder.showsDivider(before: pinned, previous: pinned))
        XCTAssertFalse(ClipboardListOrder.showsDivider(before: anotherUnpinned, previous: unpinned))
        XCTAssertFalse(ClipboardListOrder.showsDivider(before: unpinned, previous: app))
        XCTAssertFalse(ClipboardListOrder.showsDivider(before: app, previous: pinned))
    }

    private func record(
        _ text: String,
        copied: TimeInterval,
        pinned: Bool = false,
        pinnedAt: TimeInterval? = nil
    ) -> ClipboardRecord {
        ClipboardRecord(
            id: UUID(),
            kind: .text,
            text: text,
            imageHash: nil,
            imageFile: nil,
            byteCount: text.utf8.count,
            width: nil,
            height: nil,
            sourceApp: "메모",
            copiedAt: Date(timeIntervalSince1970: 1_700_000_000 + copied),
            pinned: pinned,
            pinnedAt: pinnedAt.map { Date(timeIntervalSince1970: 1_700_000_000 + $0) }
        )
    }
}
