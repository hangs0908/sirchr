import Foundation

public enum PermissionKind: String, CaseIterable, Equatable, Sendable {
    case accessibility
    case pasteboard
}

public enum PermissionGrantState: Equatable, Sendable {
    case granted
    case denied
}

public struct PermissionItem: Equatable, Identifiable, Sendable {
    public var id: String { kind.rawValue }
    public let kind: PermissionKind
    public let title: String
    public let detail: String
    public let isOptional: Bool
    public let state: PermissionGrantState

    public init(kind: PermissionKind, state: PermissionGrantState) {
        self.kind = kind
        self.state = state
        switch kind {
        case .accessibility:
            title = "손쉬운 사용"
            detail = "두 키 단축키와 바로 붙여넣기(⌥↵)에 필요합니다"
            isOptional = false
        case .pasteboard:
            title = "클립보드 접근"
            detail = "복사한 텍스트와 이미지를 자동으로 기록합니다"
            isOptional = true
        }
    }
}

public func permissionItems(
    accessibility: PermissionGrantState,
    pasteboard: PermissionGrantState
) -> [PermissionItem] {
    [
        PermissionItem(kind: .accessibility, state: accessibility),
        PermissionItem(kind: .pasteboard, state: pasteboard)
    ]
}

public func accessibilityGrantState(isTrusted: Bool) -> PermissionGrantState {
    isTrusted ? .granted : .denied
}

public enum PasteboardAccess: Equatable, Sendable {
    case allowed
    case alwaysDeny
}

public func pasteboardGrantState(_ access: PasteboardAccess) -> PermissionGrantState {
    switch access {
    case .allowed:
        return .granted
    case .alwaysDeny:
        return .denied
    }
}

public enum LaunchAtLoginState: Equatable, Sendable {
    case enabled
    case disabled
    case requiresApproval
    case unavailable(String)

    public var isOn: Bool {
        if case .enabled = self { return true }
        return false
    }
}

public enum LaunchServiceStatus: Equatable, Sendable {
    case enabled
    case notRegistered
    case requiresApproval
    case notFound
}

public func launchAtLoginState(from status: LaunchServiceStatus) -> LaunchAtLoginState {
    switch status {
    case .enabled:
        return .enabled
    case .notRegistered:
        return .disabled
    case .requiresApproval:
        return .requiresApproval
    case .notFound:
        return .unavailable("로그인 항목으로 등록할 수 있는 앱 번들이 아니에요")
    }
}
