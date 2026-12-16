import XCTest
@testable import SirchrCore

final class ShortcutTests: XCTestCase {
    func testDefaultOpenIsOptionSpaceAndDoesNotNeedAnEventTap() {
        XCTAssertEqual(KeyShortcut.defaultOpen.modifiers, KeyModifiers(option: true))
        XCTAssertEqual(KeyShortcut.defaultOpen.keyCodes, [.space])
        XCTAssertEqual(KeyShortcut.defaultOpen.symbols, ["⌥", "Space"])
        XCTAssertEqual(KeyShortcut.defaultOpen.inlineName, "⌥Space")
        XCTAssertFalse(KeyShortcut.defaultOpen.needsEventTap)
        XCTAssertNil(KeyShortcut.validate(.defaultOpen))
        XCTAssertNil(SystemShortcutCatalog.feature(matching: .defaultOpen))
        let commandSSpace = KeyShortcut(modifiers: .commandOnly, keyCodes: [.s, .space])
        XCTAssertTrue(commandSSpace.needsEventTap)
        XCTAssertNil(KeyShortcut.validate(commandSSpace))
        XCTAssertNil(SystemShortcutCatalog.feature(matching: commandSSpace))
        XCTAssertEqual(
            SystemShortcutCatalog.feature(matching: KeyShortcut(modifiers: .commandOnly, keyCodes: [.space])),
            "Spotlight 검색"
        )
        XCTAssertEqual(
            SystemShortcutCatalog.feature(
                matching: KeyShortcut(modifiers: KeyModifiers(option: true, command: true), keyCodes: [.space])
            ),
            "Finder 창에서 Spotlight 검색"
        )
        XCTAssertEqual(
            SystemShortcutCatalog.feature(matching: KeyShortcut(modifiers: .commandOnly, keyCodes: [.s])),
            "문서 저장"
        )
        let changed = KeyShortcut(modifiers: KeyModifiers(control: true, option: true), keyCodes: [.space])
        XCTAssertNil(KeyShortcut.validate(changed))
        XCTAssertFalse(changed.needsEventTap)
        XCTAssertEqual(
            KeyShortcut.validate(KeyShortcut(modifiers: KeyModifiers(shift: true), keyCodes: [.s])),
            .missingModifier
        )
    }

    func testShortcutStorageRoundTripDistinguishesDefaultAndCleared() {
        XCTAssertEqual(ShortcutDefaults.decode(nil), .defaultOpen)
        XCTAssertNil(ShortcutDefaults.decode(ShortcutDefaults.encode(nil)))
        let custom = KeyShortcut(modifiers: KeyModifiers(control: true, option: true), keyCodes: [.space])
        XCTAssertEqual(ShortcutDefaults.decode(ShortcutDefaults.encode(custom)), custom)
        XCTAssertEqual(ShortcutDefaults.decode(Data("nope".utf8)), .defaultOpen)
    }

    func testRecorderStatesMatchTheSettingsFlow() {
        var draft = ShortcutDraft.loaded(saved: .defaultOpen)
        XCTAssertEqual(draft.phase, .value(.defaultOpen))
        XCTAssertFalse(draft.canSave)
        XCTAssertFalse(draft.canRestoreDefault)
        XCTAssertNil(draft.inlineNote)
        XCTAssertNil(draft.statusText)

        draft.beginRecording()
        XCTAssertEqual(draft.phase, .recording)
        XCTAssertEqual(draft.statusText, "Esc 취소 · ⌫ 지우기")
        XCTAssertFalse(draft.canSave)
        XCTAssertFalse(draft.canRestoreDefault)
        draft.cancelRecording()
        XCTAssertFalse(draft.isDirty)
        XCTAssertEqual(draft.phase, .value(.defaultOpen))

        let changed = KeyShortcut(modifiers: KeyModifiers(control: true, option: true), keyCodes: [.space])
        draft.beginRecording()
        draft.receive(changed)
        XCTAssertNil(draft.issue)
        XCTAssertTrue(draft.canSave)
        XCTAssertTrue(draft.canRestoreDefault)
        XCTAssertEqual(draft.statusText, "저장하지 않은 변경 사항")
        XCTAssertEqual(draft.inlineNameOfDraft, "⌃⌥Space")
        draft.markSaved()
        XCTAssertFalse(draft.isDirty)

        draft.restoreDefault()
        XCTAssertEqual(draft.draft, .defaultOpen)
        XCTAssertFalse(draft.canRestoreDefault)
        XCTAssertTrue(draft.canSave)
        XCTAssertEqual(draft.statusText, "기본값으로 되돌렸어요. 저장하면 적용돼요.")
        draft.markSaved()
        XCTAssertFalse(draft.isDirty)
        XCTAssertEqual(draft.saved, .defaultOpen)

        draft.receive(KeyShortcut(modifiers: .commandOnly, keyCodes: [.space]))
        XCTAssertEqual(draft.issue, .systemConflict(feature: "Spotlight 검색"))
        XCTAssertFalse(draft.canSave)
        XCTAssertEqual(
            draft.inlineNote,
            .error("⌘Space는 Spotlight 검색에 쓰이고 있어요. 다른 조합을 눌러 주세요.")
        )

        draft.receive(changed)
        draft.noteOtherAppConflict()
        XCTAssertEqual(draft.issue, .otherAppConflict)
        XCTAssertFalse(draft.canSave)
        XCTAssertEqual(
            draft.inlineNote,
            .error("⌃⌥Space는 다른 앱이 이미 쓰고 있어요. 다른 조합을 누르거나 그 앱의 단축키를 바꿔 주세요.")
        )

        draft.receiveBareKey("V")
        XCTAssertEqual(draft.phase, .invalid("V"))
        XCTAssertEqual(draft.issue, .missingModifier)
        XCTAssertFalse(draft.canSave)
        XCTAssertTrue(draft.canRestoreDefault)
        XCTAssertEqual(draft.inlineNote, .error("⌘, ⌥, ⌃ 중 하나 이상을 함께 눌러 주세요."))

        draft.beginRecording()
        draft.cancelRecording()
        XCTAssertEqual(draft.phase, .invalid("V"))

        draft.clear()
        XCTAssertEqual(draft.phase, .empty)
        XCTAssertTrue(draft.canSave)
        XCTAssertEqual(draft.inlineNote, .info("단축키 없이 두면 메뉴 막대 아이콘으로만 열 수 있어요."))
        XCTAssertEqual(draft.statusText, "저장하지 않은 변경 사항")

        XCTAssertFalse(draft.requestClose())
        XCTAssertTrue(draft.isConfirmingClose)
        draft.continueEditing()
        XCTAssertFalse(draft.isConfirmingClose)
        draft.discardChanges()
        XCTAssertFalse(draft.isDirty)
        XCTAssertEqual(draft.draft, .defaultOpen)
        XCTAssertTrue(draft.requestClose())
    }

    func testSavingAValidChangeClearsTheDirtyFlag() {
        var draft = ShortcutDraft.loaded(saved: .defaultOpen)
        let changed = KeyShortcut(modifiers: KeyModifiers(control: true, option: true), keyCodes: [.space])
        draft.receive(changed)
        draft.markSaved()
        XCTAssertEqual(draft.saved, changed)
        XCTAssertFalse(draft.canSave)
        draft.receive(KeyShortcut(modifiers: .commandOnly, keyCodes: [.space]))
        draft.markSaved()
        XCTAssertNotEqual(draft.saved, KeyShortcut(modifiers: .commandOnly, keyCodes: [.space]))
    }
}

private extension ShortcutDraft {
    var inlineNameOfDraft: String? { draft?.inlineName }
}

private let commandSSpace = KeyShortcut(modifiers: .commandOnly, keyCodes: [.s, .space])

final class ChordTrackerTests: XCTestCase {
    func testOverlappingCommandSAndSpaceFiresOnce() {
        var tracker = ChordTracker(shortcut: commandSSpace)
        XCTAssertEqual(down(&tracker, KeyCode.s.rawValue), .hold)
        XCTAssertEqual(down(&tracker, KeyCode.space.rawValue), .fire)
        XCTAssertEqual(tracker.handle(.keyUp, key: KeyCode.space.rawValue), .hold)
        XCTAssertEqual(tracker.handle(.keyUp, key: KeyCode.s.rawValue), .hold)
        XCTAssertEqual(down(&tracker, KeyCode.s.rawValue), .hold)
        XCTAssertEqual(down(&tracker, KeyCode.space.rawValue), .fire)
    }

    func testEitherKeyOrderCompletesTheChord() {
        var tracker = ChordTracker(shortcut: commandSSpace)
        XCTAssertEqual(down(&tracker, KeyCode.space.rawValue), .hold)
        XCTAssertEqual(down(&tracker, KeyCode.s.rawValue), .fire)
    }

    func testTimeoutAndEarlyReleaseReplayInsteadOfFiring() {
        var tracker = ChordTracker(shortcut: commandSSpace)
        XCTAssertEqual(down(&tracker, KeyCode.s.rawValue), .hold)
        XCTAssertEqual(tracker.handle(.timeout), .replay)
        XCTAssertEqual(down(&tracker, KeyCode.s.rawValue), .hold)
        XCTAssertEqual(tracker.handle(.keyUp, key: KeyCode.s.rawValue), .replay)
    }

    func testExtraModifierOrUnrelatedKeyDoesNotFire() {
        var tracker = ChordTracker(shortcut: commandSSpace)
        let shifted = KeyModifiers(shift: true, command: true)
        XCTAssertEqual(tracker.handle(.keyDown, key: KeyCode.s.rawValue, modifiers: shifted), .pass)
        XCTAssertEqual(down(&tracker, KeyCode.s.rawValue), .hold)
        XCTAssertEqual(down(&tracker, KeyCode.a.rawValue), .replay)
    }

    func testReleasingCommandBeforeTheChordCompletesReplays() {
        var tracker = ChordTracker(shortcut: commandSSpace)
        XCTAssertEqual(down(&tracker, KeyCode.s.rawValue), .hold)
        XCTAssertEqual(tracker.handle(.flagsChanged, modifiers: KeyModifiers()), .replay)
    }

    func testRepeatAfterFiringDoesNotFireAgain() {
        var tracker = ChordTracker(shortcut: commandSSpace)
        XCTAssertEqual(down(&tracker, KeyCode.s.rawValue), .hold)
        XCTAssertEqual(down(&tracker, KeyCode.space.rawValue), .fire)
        let decision = tracker.handle(
            .keyDown,
            key: KeyCode.s.rawValue,
            modifiers: .commandOnly,
            isRepeat: true
        )
        XCTAssertEqual(decision, .hold)
    }

    func testSingleKeyChordFiresOnThatKey() {
        var tracker = ChordTracker(shortcut: KeyShortcut(modifiers: .commandOnly, keyCodes: [.space]))
        XCTAssertEqual(down(&tracker, KeyCode.space.rawValue), .fire)
    }

    private func down(_ tracker: inout ChordTracker, _ key: UInt16) -> ChordDecision {
        tracker.handle(.keyDown, key: key, modifiers: .commandOnly)
    }
}
