import XCTest
@testable import SirchrCore

final class PermissionOnboardingTests: XCTestCase {
    func testGuideUsesOnlyThePermissionsOnTheSettingsCard() {
        XCTAssertEqual(PermissionKind.allCases, [.accessibility, .pasteboard])

        let accessibility = permissionOnboardingCopy(for: .accessibility)
        XCTAssertEqual(accessibility.title, "손쉬운 사용")
        XCTAssertEqual(
            accessibility.reason,
            "⌥↵로 이전 앱에 바로 붙여넣고, 키를 두 개 쓰는 단축키로 창을 열려면 필요해요."
        )
        XCTAssertEqual(accessibility.grantTitle, "허용하기")
        XCTAssertFalse(accessibility.isOptional)

        let pasteboard = permissionOnboardingCopy(for: .pasteboard)
        XCTAssertEqual(pasteboard.title, "클립보드 접근")
        XCTAssertEqual(
            pasteboard.reason,
            "복사한 글과 이미지를 기록하려면 클립보드를 읽어야 해요. macOS 15.4 이상에서는 허용 여부를 직접 고를 수 있어요."
        )
        XCTAssertEqual(pasteboard.grantTitle, "허용하기")
        XCTAssertTrue(pasteboard.isOptional)
    }

    func testStatusTextMatchesGrantState() {
        XCTAssertEqual(permissionOnboardingStatusText(.granted), "허용됨")
        XCTAssertEqual(permissionOnboardingStatusText(.denied), "아직 허용되지 않음")
    }

    func testStepsMoveInSettingsOrderAndCanSkipWithoutAGrant() {
        var draft = PermissionOnboardingDraft()
        XCTAssertEqual(draft.steps, [.accessibility, .pasteboard])
        XCTAssertEqual(draft.currentKind, .accessibility)
        XCTAssertEqual(draft.progressLabel, "1 / 2")
        XCTAssertFalse(draft.canGoBack)
        XCTAssertEqual(draft.continueTitle, "다음")

        XCTAssertFalse(draft.continueWithoutGrant())
        XCTAssertEqual(draft.currentKind, .pasteboard)
        XCTAssertEqual(draft.progressLabel, "2 / 2")
        XCTAssertTrue(draft.canGoBack)
        XCTAssertTrue(draft.isLastStep)
        XCTAssertEqual(draft.continueTitle, "시작하기")

        draft.goBack()
        XCTAssertEqual(draft.currentKind, .accessibility)

        XCTAssertFalse(draft.continueWithoutGrant())
        XCTAssertTrue(draft.continueWithoutGrant())
        XCTAssertEqual(draft.currentKind, .pasteboard)
    }

    func testFreshInstallShowsTheGuide() {
        let decision = permissionOnboardingLaunchDecision(
            PermissionOnboardingLaunchState(
                finished: false,
                inProgress: false,
                savedShortcutPresent: false,
                didPromptAccessibility: false,
                historyDirectoryExisted: false
            )
        )
        XCTAssertEqual(decision, .show)
    }

    func testExistingInstallDoesNotShowTheGuideAutomatically() {
        let shortcut = permissionOnboardingLaunchDecision(
            PermissionOnboardingLaunchState(
                finished: false,
                inProgress: false,
                savedShortcutPresent: true,
                didPromptAccessibility: false,
                historyDirectoryExisted: false
            )
        )
        let prompt = permissionOnboardingLaunchDecision(
            PermissionOnboardingLaunchState(
                finished: false,
                inProgress: false,
                savedShortcutPresent: false,
                didPromptAccessibility: true,
                historyDirectoryExisted: false
            )
        )
        let historyFolder = permissionOnboardingLaunchDecision(
            PermissionOnboardingLaunchState(
                finished: false,
                inProgress: false,
                savedShortcutPresent: false,
                didPromptAccessibility: false,
                historyDirectoryExisted: true
            )
        )
        XCTAssertEqual(shortcut, .skipAndMarkFinished)
        XCTAssertEqual(prompt, .skipAndMarkFinished)
        XCTAssertEqual(historyFolder, .skipAndMarkFinished)
    }

    func testFinishedGuideStaysClosedAndUnfinishedGuideCanResume() {
        let finished = permissionOnboardingLaunchDecision(
            PermissionOnboardingLaunchState(
                finished: true,
                inProgress: true,
                savedShortcutPresent: false,
                didPromptAccessibility: false,
                historyDirectoryExisted: true
            )
        )
        let unfinished = permissionOnboardingLaunchDecision(
            PermissionOnboardingLaunchState(
                finished: false,
                inProgress: true,
                savedShortcutPresent: false,
                didPromptAccessibility: false,
                historyDirectoryExisted: true
            )
        )
        XCTAssertEqual(finished, .skip)
        XCTAssertEqual(unfinished, .show)
    }
}
