import Foundation

public struct PermissionOnboardingCopy: Equatable, Sendable {
    public var title: String
    public var reason: String
    public var grantTitle: String
    public var isOptional: Bool

    public init(title: String, reason: String, grantTitle: String, isOptional: Bool) {
        self.title = title
        self.reason = reason
        self.grantTitle = grantTitle
        self.isOptional = isOptional
    }
}

public func permissionOnboardingCopy(for kind: PermissionKind) -> PermissionOnboardingCopy {
    switch kind {
    case .accessibility:
        return PermissionOnboardingCopy(
            title: "손쉬운 사용",
            reason: "⌥↵로 이전 앱에 바로 붙여넣고, 키를 두 개 쓰는 단축키로 창을 열려면 필요해요.",
            grantTitle: "허용하기",
            isOptional: false
        )
    case .pasteboard:
        return PermissionOnboardingCopy(
            title: "클립보드 접근",
            reason: "복사한 글과 이미지를 기록하려면 클립보드를 읽어야 해요. macOS 15.4 이상에서는 허용 여부를 직접 고를 수 있어요.",
            grantTitle: "허용하기",
            isOptional: true
        )
    }
}

public func permissionOnboardingStatusText(_ state: PermissionGrantState) -> String {
    switch state {
    case .granted:
        return "허용됨"
    case .denied:
        return "아직 허용되지 않음"
    }
}

public struct PermissionOnboardingDraft: Equatable, Sendable {
    public private(set) var stepIndex: Int
    public let steps: [PermissionKind]

    public init(steps: [PermissionKind] = PermissionKind.allCases) {
        self.steps = steps
        self.stepIndex = 0
    }

    public var currentKind: PermissionKind? {
        guard steps.indices.contains(stepIndex) else { return nil }
        return steps[stepIndex]
    }

    public var isLastStep: Bool {
        steps.isEmpty || stepIndex >= steps.count - 1
    }

    public var canGoBack: Bool {
        stepIndex > 0
    }

    public var progressLabel: String {
        guard !steps.isEmpty else { return "0 / 0" }
        return "\(min(stepIndex + 1, steps.count)) / \(steps.count)"
    }

    public var continueTitle: String {
        isLastStep ? "시작하기" : "다음"
    }

    public mutating func goBack() {
        guard canGoBack else { return }
        stepIndex -= 1
    }

    /// Moves forward without requiring the current permission.
    /// Returns true when the guide should close.
    public mutating func continueWithoutGrant() -> Bool {
        if isLastStep { return true }
        stepIndex += 1
        return false
    }
}

public struct PermissionOnboardingLaunchState: Equatable, Sendable {
    public var finished: Bool
    public var inProgress: Bool
    public var savedShortcutPresent: Bool
    public var didPromptAccessibility: Bool
    public var historyDirectoryExisted: Bool

    public init(
        finished: Bool,
        inProgress: Bool,
        savedShortcutPresent: Bool,
        didPromptAccessibility: Bool,
        historyDirectoryExisted: Bool
    ) {
        self.finished = finished
        self.inProgress = inProgress
        self.savedShortcutPresent = savedShortcutPresent
        self.didPromptAccessibility = didPromptAccessibility
        self.historyDirectoryExisted = historyDirectoryExisted
    }
}

public enum PermissionOnboardingLaunchDecision: Equatable, Sendable {
    case show
    case skipAndMarkFinished
    case skip
}

/// First launch shows the guide. A previous install is inferred from the
/// existing stores: a saved shortcut, the one-time Accessibility prompt flag,
/// or the clipboard folder that every earlier launch already created.
/// An unfinished guide is shown again even after that folder exists.
public func permissionOnboardingLaunchDecision(
    _ state: PermissionOnboardingLaunchState
) -> PermissionOnboardingLaunchDecision {
    if state.finished { return .skip }
    if state.inProgress { return .show }
    if state.savedShortcutPresent || state.didPromptAccessibility || state.historyDirectoryExisted {
        return .skipAndMarkFinished
    }
    return .show
}
