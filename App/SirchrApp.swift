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
    // Width is 25 pt. Height follows the bitmap aspect ratio, so the wide window stays wide.
    // MenuBarIcon.png is the @2x canvas (50×50). MenuBarIcon18.png is the @1x canvas (25×25).
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 25, height: 25))
        addRepresentation(named: "MenuBarIcon18", to: image)
        addRepresentation(named: "MenuBarIcon", to: image)
        if let rep = image.representations.first {
            image.size = rep.size
        }
        image.isTemplate = true
        return image
    }()

    private static func addRepresentation(named name: String, to image: NSImage) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let data = try? Data(contentsOf: url),
              let rep = NSBitmapImageRep(data: data) else {
            return
        }
        let pixelsWide = CGFloat(max(rep.pixelsWide, 1))
        let pixelsHigh = CGFloat(max(rep.pixelsHigh, 1))
        rep.size = NSSize(width: 25, height: 25 * pixelsHigh / pixelsWide)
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
        Button("권한 안내…") {
            AppRuntime.shared?.openPermissionOnboarding()
        }
        Button("기록 비우기…") {
            model.clearHistory()
        }
        .disabled(!model.records.contains { !$0.pinned })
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
