import Foundation

public struct SystemShortcut: Equatable {
    public var shortcut: KeyShortcut
    public var feature: String
}

public enum SystemShortcutCatalog {
    public static func feature(matching shortcut: KeyShortcut) -> String? {
        entries.first { sameChord($0.shortcut, shortcut) }?.feature
    }

    public static let entries: [SystemShortcut] = [
        entry(.commandOnly, [.space], "Spotlight 검색"),
        entry(KeyModifiers(option: true, command: true), [.space], "Finder 창에서 Spotlight 검색"),
        entry(KeyModifiers(control: true, command: true), [.space], "문자 뷰어"),
        entry(KeyModifiers(shift: true, command: true), [.space], "활성 윈도우에 대해 Siri에게 묻기"),
        entry(.commandOnly, [.tab], "앱 전환"),
        entry(.commandOnly, [.q], "앱 종료"),
        entry(.commandOnly, [.w], "창 닫기"),
        entry(.commandOnly, [.s], "문서 저장"),
        entry(KeyModifiers(shift: true, command: true), [.s], "별도 저장"),
        entry(.commandOnly, [.c], "복사"),
        entry(.commandOnly, [.v], "붙여넣기"),
        entry(.commandOnly, [.x], "잘라내기"),
        entry(.commandOnly, [.z], "실행 취소"),
        entry(KeyModifiers(shift: true, command: true), [.z], "다시 실행"),
        entry(.commandOnly, [.a], "모두 선택"),
        entry(.commandOnly, [.h], "앱 가리기"),
        entry(.commandOnly, [.m], "최소화"),
        entry(.commandOnly, [.f], "찾기"),
        entry(.commandOnly, [.p], "프린트"),
        entry(.commandOnly, [.o], "열기"),
        entry(.commandOnly, [.n], "새로운 항목"),
        entry(.commandOnly, [.t], "새로운 탭"),
        entry(.commandOnly, [.grave], "다음 윈도우"),
        entry(KeyModifiers(option: true, command: true), [.escape], "강제 종료"),
        entry(KeyModifiers(shift: true, command: true), [.three], "전체 화면 스크린샷"),
        entry(KeyModifiers(shift: true, command: true), [.four], "선택 영역 스크린샷"),
        entry(KeyModifiers(shift: true, command: true), [.five], "스크린샷 및 화면 기록"),
        entry(KeyModifiers(control: true), [.upArrow], "Mission Control"),
        entry(KeyModifiers(control: true), [.downArrow], "현재 앱의 모든 윈도우"),
        entry(KeyModifiers(control: true), [.space], "이전 입력 소스")
    ]

    private static func entry(
        _ modifiers: KeyModifiers,
        _ keys: [KeyCode],
        _ feature: String
    ) -> SystemShortcut {
        SystemShortcut(shortcut: KeyShortcut(modifiers: modifiers, keyCodes: keys), feature: feature)
    }

    private static func sameChord(_ lhs: KeyShortcut, _ rhs: KeyShortcut) -> Bool {
        lhs.modifiers == rhs.modifiers && lhs.keySet == rhs.keySet
    }
}
