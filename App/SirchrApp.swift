import AppKit
import SwiftUI

@main
struct SirchrApp: App {
    @NSApplicationDelegateAdaptor(AppRuntime.self) private var runtime

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
        } label: {
            Image(nsImage: MenuBarIcon.image)
                .renderingMode(.original)
                .accessibilityLabel("sirchr")
        }
        .menuBarExtraStyle(.menu)
    }
}

private enum MenuBarIcon {
    // App/MenuBarIcon.png is 36×36 pixels. Point size 18 matches the menu bar.
    static let image: NSImage = {
        let loaded = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png")
            .flatMap { NSImage(contentsOf: $0) }
        let image = loaded ?? NSImage(size: NSSize(width: 18, height: 18))
        image.isTemplate = false
        image.size = NSSize(width: 18, height: 18)
        return image
    }()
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
