import SwiftUI

struct ClipboardPinMark: View {
    var selected: Bool
    var onSelection: Color
    var secondary: Color

    var body: some View {
        Image(systemName: "pin.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(selected ? onSelection : secondary)
            .accessibilityLabel("고정됨")
    }
}
