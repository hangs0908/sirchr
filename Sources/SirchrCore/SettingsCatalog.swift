import Foundation

public enum SystemLinks {
    public static let accessibilityPrivacy =
        "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
    public static let inputMonitoring =
        "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ListenEvent"
    public static let pasteboardPrivacy =
        "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Pasteboard"
    public static let privacy =
        "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
}

public enum SettingsCatalog {
    public static let panes: [SettingsPane] = [
        pane(
            "wifi", "Wi-Fi", ["Wi-Fi", "WiFi", "와이파이"],
            "x-apple.systempreferences:com.apple.wifi-settings-extension"),
        pane(
            "bluetooth", "블루투스", ["Bluetooth", "블루투스"],
            "x-apple.systempreferences:com.apple.BluetoothSettings"),
        pane(
            "network", "네트워크", ["Network", "네트워크"],
            "x-apple.systempreferences:com.apple.Network-Settings.extension"),
        pane(
            "battery", "배터리", ["Battery", "배터리"],
            "x-apple.systempreferences:com.apple.Battery-Settings.extension"),
        pane(
            "general", "일반", ["General", "일반"],
            "x-apple.systempreferences:com.apple.systempreferences.GeneralSettings"),
        pane(
            "about", "정보", ["About", "정보", "이 Mac에 관하여"],
            "x-apple.systempreferences:com.apple.SystemProfiler.AboutExtension"),
        pane(
            "software-update", "소프트웨어 업데이트", ["Software Update", "업데이트"],
            "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"),
        pane(
            "storage", "저장 공간", ["Storage", "저장 공간"],
            "x-apple.systempreferences:com.apple.settings.Storage"),
        pane(
            "airdrop", "AirDrop 및 Handoff", ["AirDrop", "Handoff", "에어드롭"],
            "x-apple.systempreferences:com.apple.AirDrop-Handoff-Settings.extension"),
        pane(
            "passwords", "자동 완성 및 암호", ["Passwords", "암호", "비밀번호"],
            "x-apple.systempreferences:com.apple.Passwords-Settings.extension"),
        pane(
            "date-time", "날짜 및 시간", ["Date", "Time", "날짜", "시간"],
            "x-apple.systempreferences:com.apple.Date-Time-Settings.extension"),
        pane(
            "language", "언어 및 지역", ["Language", "Region", "언어", "지역"],
            "x-apple.systempreferences:com.apple.Localization-Settings.extension"),
        pane(
            "login-items", "로그인 항목", ["Login Items", "로그인 항목", "확장"],
            "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"),
        pane(
            "sharing", "공유", ["Sharing", "공유"],
            "x-apple.systempreferences:com.apple.Sharing-Settings.extension"),
        pane(
            "startup-disk", "시동 디스크", ["Startup Disk", "시동 디스크"],
            "x-apple.systempreferences:com.apple.Startup-Disk-Settings.extension"),
        pane(
            "time-machine", "Time Machine", ["Time Machine", "타임머신", "백업"],
            "x-apple.systempreferences:com.apple.Time-Machine-Settings.extension"),
        pane(
            "accessibility", "손쉬운 사용", ["Accessibility", "손쉬운 사용", "접근성"],
            "x-apple.systempreferences:com.apple.Accessibility-Settings.extension"),
        pane(
            "appearance", "모양", ["Appearance", "모양", "다크 모드", "Dark Mode"],
            "x-apple.systempreferences:com.apple.Appearance-Settings.extension"),
        pane(
            "menu-bar", "메뉴 막대 및 제어 센터", ["Control Center", "Menu Bar", "제어 센터", "메뉴 막대"],
            "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension"),
        pane(
            "siri", "Apple Intelligence 및 Siri", ["Siri", "Apple Intelligence"],
            "x-apple.systempreferences:com.apple.Siri-Settings.extension"),
        pane(
            "desktop", "데스크탑 및 Dock", ["Desktop", "Dock", "데스크탑", "독"],
            "x-apple.systempreferences:com.apple.Desktop-Settings.extension"),
        pane(
            "displays", "디스플레이", ["Display", "Displays", "디스플레이", "모니터", "화면"],
            "x-apple.systempreferences:com.apple.Displays-Settings.extension"),
        pane(
            "spotlight", "Spotlight", ["Spotlight", "스포트라이트"],
            "x-apple.systempreferences:com.apple.Spotlight-Settings.extension"),
        pane(
            "wallpaper", "배경화면", ["Wallpaper", "배경화면", "바탕화면"],
            "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension"),
        pane(
            "notifications", "알림", ["Notifications", "알림"],
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension"),
        pane(
            "sound", "사운드", ["Sound", "사운드", "소리", "볼륨"],
            "x-apple.systempreferences:com.apple.Sound-Settings.extension"),
        pane(
            "focus", "집중 모드", ["Focus", "집중 모드", "방해금지"],
            "x-apple.systempreferences:com.apple.Focus-Settings.extension"),
        pane(
            "screen-time", "스크린 타임", ["Screen Time", "스크린 타임"],
            "x-apple.systempreferences:com.apple.Screen-Time-Settings.extension"),
        pane(
            "lock-screen", "잠금 화면", ["Lock Screen", "잠금 화면"],
            "x-apple.systempreferences:com.apple.Lock-Screen-Settings.extension"),
        pane("privacy", "개인정보 보호 및 보안", ["Privacy", "Security", "개인정보", "보안"], SystemLinks.privacy),
        pane(
            "privacy.accessibility", "손쉬운 사용 권한", ["Accessibility", "손쉬운 사용 권한"],
            SystemLinks.accessibilityPrivacy),
        pane(
            "privacy.camera", "카메라", ["Camera", "카메라"],
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Camera"),
        pane(
            "privacy.microphone", "마이크", ["Microphone", "마이크"],
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Microphone"),
        pane(
            "privacy.full-disk", "전체 디스크 접근", ["Full Disk Access", "전체 디스크"],
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"),
        pane("privacy.input", "입력 모니터링", ["Input Monitoring", "입력 모니터링"], SystemLinks.inputMonitoring),
        pane(
            "privacy.pasteboard", "다른 앱에서 붙여넣기", ["Pasteboard", "Clipboard", "클립보드"],
            SystemLinks.pasteboardPrivacy),
        pane(
            "touch-id", "Touch ID 및 암호", ["Touch ID", "Password", "암호"],
            "x-apple.systempreferences:com.apple.Touch-ID-Settings.extension"),
        pane(
            "users", "사용자 및 그룹", ["Users", "Groups", "사용자", "그룹"],
            "x-apple.systempreferences:com.apple.Users-Groups-Settings.extension"),
        pane(
            "internet-accounts", "인터넷 계정", ["Internet Accounts", "인터넷 계정"],
            "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension"),
        pane(
            "game-center", "Game Center", ["Game Center", "게임 센터"],
            "x-apple.systempreferences:com.apple.Game-Center-Settings.extension"),
        pane(
            "wallet", "지갑 및 Apple Pay", ["Wallet", "Apple Pay", "지갑"],
            "x-apple.systempreferences:com.apple.WalletSettingsExtension"),
        pane(
            "keyboard", "키보드", ["Keyboard", "키보드"],
            "x-apple.systempreferences:com.apple.Keyboard-Settings.extension"),
        pane(
            "trackpad", "트랙패드", ["Trackpad", "트랙패드"],
            "x-apple.systempreferences:com.apple.Trackpad-Settings.extension"),
        pane(
            "mouse", "마우스", ["Mouse", "마우스"],
            "x-apple.systempreferences:com.apple.Mouse-Settings.extension"),
        pane(
            "printers", "프린터 및 스캐너", ["Printers", "Scanners", "프린터", "스캐너"],
            "x-apple.systempreferences:com.apple.preference.printfax")
    ]

    public static func pane(id: String) -> SettingsPane? {
        panes.first { $0.id == id }
    }

    private static func pane(
        _ id: String,
        _ name: String,
        _ keywords: [String],
        _ url: String
    ) -> SettingsPane {
        SettingsPane(id: id, name: name, keywords: keywords, url: url)
    }
}
