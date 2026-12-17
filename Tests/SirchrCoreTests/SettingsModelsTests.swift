import XCTest
@testable import SirchrCore

final class SettingsModelsTests: XCTestCase {
    func testPermissionItemsUseOnlyAccessibilityAndPasteboard() {
        XCTAssertEqual(PermissionKind.allCases, [.accessibility, .pasteboard])

        let required = PermissionItem(kind: .accessibility, state: .denied)
        XCTAssertEqual(required.id, "accessibility")
        XCTAssertEqual(required.title, "손쉬운 사용")
        XCTAssertEqual(required.detail, "두 키 단축키와 바로 붙여넣기(⌥↵)에 필요합니다")
        XCTAssertFalse(required.isOptional)
        XCTAssertEqual(required.state, .denied)

        let optional = PermissionItem(kind: .pasteboard, state: .granted)
        XCTAssertEqual(optional.id, "pasteboard")
        XCTAssertEqual(optional.title, "클립보드 접근")
        XCTAssertEqual(optional.detail, "복사한 텍스트와 이미지를 자동으로 기록합니다")
        XCTAssertTrue(optional.isOptional)
        XCTAssertEqual(optional.state, .granted)
    }

    func testPermissionCatalogKeepsAccessibilityBeforePasteboard() {
        let items = permissionItems(accessibility: .granted, pasteboard: .denied)
        XCTAssertEqual(items.map(\.kind), [.accessibility, .pasteboard])
        XCTAssertEqual(items.map(\.state), [.granted, .denied])
        XCTAssertEqual(items.map(\.isOptional), [false, true])
    }

    func testGrantStateFollowsTrustAndPasteboardDenial() {
        XCTAssertEqual(accessibilityGrantState(isTrusted: true), .granted)
        XCTAssertEqual(accessibilityGrantState(isTrusted: false), .denied)
        XCTAssertEqual(pasteboardGrantState(.allowed), .granted)
        XCTAssertEqual(pasteboardGrantState(.alwaysDeny), .denied)
    }

    func testLaunchAtLoginIsOnOnlyWhenEnabled() {
        XCTAssertTrue(LaunchAtLoginState.enabled.isOn)
        XCTAssertFalse(LaunchAtLoginState.disabled.isOn)
        XCTAssertFalse(LaunchAtLoginState.requiresApproval.isOn)
        XCTAssertFalse(LaunchAtLoginState.unavailable("등록에 실패했어요").isOn)
        XCTAssertNotEqual(
            LaunchAtLoginState.unavailable("등록에 실패했어요"),
            LaunchAtLoginState.unavailable("다른 이유")
        )
    }

    func testLaunchServiceStatusMapsOntoSettingsState() {
        XCTAssertEqual(launchAtLoginState(from: .enabled), .enabled)
        XCTAssertEqual(launchAtLoginState(from: .notRegistered), .disabled)
        XCTAssertEqual(launchAtLoginState(from: .requiresApproval), .requiresApproval)
        XCTAssertEqual(
            launchAtLoginState(from: .notFound),
            .unavailable("로그인 항목으로 등록할 수 있는 앱 번들이 아니에요")
        )
    }
}
