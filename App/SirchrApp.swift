import SwiftUI

@main
struct SirchrApp: App {
    @NSApplicationDelegateAdaptor(AppRuntime.self) private var runtime

    var body: some Scene {
        MenuBarExtra("sirchr", systemImage: "magnifyingglass") {
            MenuContent()
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuContent: View {
    @ObservedObject private var model = AppModel.shared

    var body: some View {
        Button(openTitle) {
            AppRuntime.shared?.toggleSearch()
        }
        Button("설정…") {
            AppRuntime.shared?.openSettings()
        }
        .keyboardShortcut(",", modifiers: [.command])
        if model.savedShortcutNeedsTap && !model.accessibilityTrusted {
            Button("손쉬운 사용 허용…") {
                AppRuntime.shared?.promptAccessibility()
            }
        }
        Divider()
        Button("sirchr 종료") {
            NSApp.terminate(nil)
        }
    }

    private var openTitle: String {
        if let name = model.shortcutDraft.saved?.inlineName {
            return "sirchr 열기 (\(name))"
        }
        return "sirchr 열기"
    }
}
