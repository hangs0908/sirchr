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
                .renderingMode(.template)
                .accessibilityLabel("sirchr")
        }
        .menuBarExtraStyle(.menu)
    }
}

private enum MenuBarIcon {
    // 18 pt template glyph. MenuBarIcon.png is 36×36 (@2x). MenuBarIcon18.png is 18×18.
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18))
        addRepresentation(named: "MenuBarIcon18", to: image)
        addRepresentation(named: "MenuBarIcon", to: image)
        image.isTemplate = true
        return image
    }()

    private static func addRepresentation(named name: String, to image: NSImage) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let rep = NSBitmapImageRep(contentsOf: url) else {
            return
        }
        rep.size = NSSize(width: 18, height: 18)
        image.addRepresentation(rep)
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
