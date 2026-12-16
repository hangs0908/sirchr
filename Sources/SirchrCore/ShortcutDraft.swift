import Foundation

public enum RecorderPhase: Equatable {
    case recording
    case empty
    case invalid(String)
    case value(KeyShortcut)
}

public enum InlineNote: Equatable {
    case error(String)
    case warning(String)
    case info(String)
}

public struct ShortcutDraft: Equatable {
    private struct Snapshot: Equatable {
        var draft: KeyShortcut?
        var invalidKeyLabel: String?
        var issue: ShortcutIssue?
        var didRestoreDefault: Bool
    }

    public private(set) var saved: KeyShortcut?
    public private(set) var draft: KeyShortcut?
    public private(set) var invalidKeyLabel: String?
    public private(set) var issue: ShortcutIssue?
    public private(set) var isRecording: Bool
    public private(set) var didRestoreDefault: Bool
    public private(set) var isConfirmingClose: Bool
    private var snapshot: Snapshot?

    public static func loaded(saved: KeyShortcut?) -> ShortcutDraft {
        ShortcutDraft(
            saved: saved,
            draft: saved,
            invalidKeyLabel: nil,
            issue: KeyShortcut.validate(saved),
            isRecording: false,
            didRestoreDefault: false,
            isConfirmingClose: false,
            snapshot: nil
        )
    }

    public var isDirty: Bool {
        draft != saved || invalidKeyLabel != nil
    }

    public var canSave: Bool {
        isDirty && issue == nil && invalidKeyLabel == nil && !isRecording
    }

    public var canRestoreDefault: Bool {
        !isRecording && (draft != .defaultOpen || invalidKeyLabel != nil)
    }

    public var phase: RecorderPhase {
        if isRecording { return .recording }
        if let invalidKeyLabel { return .invalid(invalidKeyLabel) }
        if let draft { return .value(draft) }
        return .empty
    }

    public var statusText: String? {
        if isRecording { return "Esc 취소 · ⌫ 지우기" }
        if didRestoreDefault && isDirty && issue == nil && invalidKeyLabel == nil {
            return "기본값으로 되돌렸어요. 저장하면 적용돼요."
        }
        if isDirty && issue == nil && invalidKeyLabel == nil {
            return "저장하지 않은 변경 사항"
        }
        return nil
    }

    public var inlineNote: InlineNote? {
        if isRecording { return nil }
        if invalidKeyLabel != nil, issue == .missingModifier {
            return .error("⌘, ⌥, ⌃ 중 하나 이상을 함께 눌러 주세요.")
        }
        if case .systemConflict(let feature) = issue, let draft {
            return .error("\(draft.inlineName)는 \(feature)에 쓰이고 있어요. 다른 조합을 눌러 주세요.")
        }
        if case .otherAppConflict = issue, let draft {
            return .error("\(draft.inlineName)는 다른 앱이 이미 쓰고 있어요. 다른 조합을 누르거나 그 앱의 단축키를 바꿔 주세요.")
        }
        if draft == nil && invalidKeyLabel == nil {
            return .info("단축키 없이 두면 메뉴 막대 아이콘으로만 열 수 있어요.")
        }
        return nil
    }

    public mutating func beginRecording() {
        guard !isRecording else { return }
        snapshot = Snapshot(
            draft: draft,
            invalidKeyLabel: invalidKeyLabel,
            issue: issue,
            didRestoreDefault: didRestoreDefault
        )
        isRecording = true
        invalidKeyLabel = nil
        issue = nil
    }

    public mutating func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
        if let snapshot {
            draft = snapshot.draft
            invalidKeyLabel = snapshot.invalidKeyLabel
            issue = snapshot.issue
            didRestoreDefault = snapshot.didRestoreDefault
        }
        self.snapshot = nil
    }

    public mutating func clear() {
        isRecording = false
        snapshot = nil
        draft = nil
        invalidKeyLabel = nil
        issue = nil
        didRestoreDefault = false
    }

    public mutating func restoreDefault() {
        guard canRestoreDefault else { return }
        isRecording = false
        snapshot = nil
        draft = .defaultOpen
        invalidKeyLabel = nil
        issue = KeyShortcut.validate(.defaultOpen)
        didRestoreDefault = draft != saved
    }

    public mutating func receive(_ shortcut: KeyShortcut) {
        isRecording = false
        snapshot = nil
        draft = shortcut
        invalidKeyLabel = nil
        issue = KeyShortcut.validate(shortcut)
        didRestoreDefault = false
    }

    public mutating func receiveBareKey(_ label: String) {
        isRecording = false
        snapshot = nil
        invalidKeyLabel = label
        issue = .missingModifier
        didRestoreDefault = false
    }

    public mutating func noteOtherAppConflict() {
        guard draft != nil else { return }
        issue = .otherAppConflict
    }

    public mutating func requestClose() -> Bool {
        if isRecording {
            cancelRecording()
        }
        if isDirty {
            isConfirmingClose = true
            return false
        }
        return true
    }

    public mutating func continueEditing() {
        isConfirmingClose = false
    }

    public mutating func discardChanges() {
        draft = saved
        invalidKeyLabel = nil
        issue = KeyShortcut.validate(saved)
        didRestoreDefault = false
        isRecording = false
        snapshot = nil
        isConfirmingClose = false
    }

    public mutating func markSaved() {
        guard canSave else { return }
        saved = draft
        didRestoreDefault = false
        isConfirmingClose = false
        issue = KeyShortcut.validate(saved)
    }
}
