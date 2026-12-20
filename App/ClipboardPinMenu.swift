import AppKit
import SirchrCore
import SwiftUI

@MainActor
func activateSearchHit(_ hit: SearchHit, model: AppModel) {
    let paste = NSEvent.modifierFlags.contains(.option)
    if let index = model.result.hits.firstIndex(where: { $0.id == hit.id }) {
        model.selection = index
    }
    if paste {
        if case .clipboard = hit { model.perform(hit, true) }
    } else {
        model.perform(hit, false)
    }
}

struct ClipboardPinMenu: ViewModifier {
    let hit: SearchHit
    @ObservedObject var model: AppModel

    func body(content: Content) -> some View {
        if case .clipboard(let record) = hit {
            content.contextMenu {
                Button(currentRecord(record).pinned ? "고정 해제" : "고정") {
                    toggle(record)
                }
            }
        } else {
            content
        }
    }

    private func currentRecord(_ record: ClipboardRecord) -> ClipboardRecord {
        model.records.first(where: { $0.id == record.id }) ?? record
    }

    private func toggle(_ record: ClipboardRecord) {
        if let index = model.result.hits.firstIndex(where: { $0.id == hit.id }) {
            model.selection = index
        }
        model.togglePin(currentRecord(record))
    }
}
