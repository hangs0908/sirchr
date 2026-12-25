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

    func testUnpinReturnsItemToCopyTimePosition() {
        let newest = record("가장 최근", copied: 30)
        let middle = record("중간", copied: 20, pinned: false, pinnedAt: nil)
        let oldest = record("가장 오래됨", copied: 10)
        let ordered = ClipboardListOrder.ordered([newest, oldest, middle])
        XCTAssertEqual(ordered.map(\.text), ["가장 최근", "중간", "가장 오래됨"])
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

    func testDividerShowsOnlyWhenPinnedAndUnpinnedItemsBothExist() {
        let pinned = record("고정", copied: 10, pinned: true, pinnedAt: 40)
        let unpinned = record("일반", copied: 20)
        XCTAssertTrue(ClipboardListOrder.showsDivider(in: [pinned, unpinned]))
        XCTAssertFalse(ClipboardListOrder.showsDivider(in: [pinned]))
        XCTAssertFalse(ClipboardListOrder.showsDivider(in: [unpinned]))
        XCTAssertFalse(ClipboardListOrder.showsDivider(in: []))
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
