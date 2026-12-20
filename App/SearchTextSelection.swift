import AppKit
import SirchrCore

enum SearchTextSelection {
    static func hasSelection(in window: NSWindow) -> Bool {
        hasSelection(in: window.firstResponder) || hasSelection(in: window.contentView)
    }

    private static func hasSelection(in object: Any?) -> Bool {
        if let textView = object as? NSTextView, textView.selectedRange().length > 0 {
            return true
        }
        if let field = object as? NSTextField,
           let editor = field.currentEditor() as? NSTextView,
           editor.selectedRange().length > 0 {
            return true
        }
        guard let view = object as? NSView else { return false }
        return view.subviews.contains { hasSelection(in: $0) }
    }
}

@MainActor
enum SearchClipboardCopy {
    static func copyIfNeeded(model: AppModel, panel: NSWindow) -> Bool {
        let selectedIsClipboard: Bool
        if case .clipboard = model.selectedHit {
            selectedIsClipboard = true
        } else {
            selectedIsClipboard = false
        }
        guard ClipboardCopyRouting.copiesSelectedItem(
            selectedIsClipboard: selectedIsClipboard,
            queryHasSelection: SearchTextSelection.hasSelection(in: panel)
        ), let hit = model.selectedHit else { return false }
        model.perform(hit, false)
        return true
    }
}
