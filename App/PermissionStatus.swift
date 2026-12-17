import AppKit
import SirchrCore

enum PermissionStatus {
    static func current() -> [PermissionItem] {
        permissionItems(
            accessibility: accessibilityGrantState(isTrusted: Accessibility.isTrusted),
            pasteboard: pasteboardGrantState(livePasteboardAccess())
        )
    }

    private static func livePasteboardAccess() -> PasteboardAccess {
        // macOS 15.4+ uses .alwaysDeny when clipboard reads are blocked.
        // Older systems, and .ask or .default, still let the history monitor read.
        guard #available(macOS 15.4, *) else { return .allowed }
        if NSPasteboard.general.accessBehavior == .alwaysDeny {
            return .alwaysDeny
        }
        return .allowed
    }
}
