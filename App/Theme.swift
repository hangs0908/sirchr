import SwiftUI

struct Palette {
    var window: Color
    var subtle: Color
    var hover: Color
    var text: Color
    var secondary: Color
    var selection: Color
    var onSelection: Color
    var accent: Color
    var danger: Color
    var warningBackground: Color
    var warningText: Color
    var positive: Color
    var border: Color
    var separator: Color
    var recording: Color

    static func resolve(_ scheme: ColorScheme) -> Palette {
        scheme == .dark ? .dark : .light
    }

    static let light = Palette(
        window: Color(hex: 0xFFFFFF),
        subtle: Color(hex: 0xF5F5F7),
        hover: Color(hex: 0xE8E8ED),
        text: Color(hex: 0x1D1D1F),
        secondary: Color(hex: 0x636368),
        selection: Color(hex: 0x0066CC),
        onSelection: .white,
        accent: Color(hex: 0x0066CC),
        danger: Color(hex: 0xB3261E),
        warningBackground: Color(hex: 0xFFF4D6),
        warningText: Color(hex: 0x6B4A00),
        positive: Color(hex: 0x0D7A32),
        border: Color(hex: 0x76767B),
        separator: Color.black.opacity(0.12),
        recording: Color(hex: 0xEAF2FC)
    )

    static let dark = Palette(
        window: Color(hex: 0x1E1E1E),
        subtle: Color(hex: 0x2C2C2E),
        hover: Color(hex: 0x3A3A3C),
        text: Color(hex: 0xF5F5F7),
        secondary: Color(hex: 0xAEAEB2),
        selection: Color(hex: 0x0A64D6),
        onSelection: .white,
        accent: Color(hex: 0x409CFF),
        danger: Color(hex: 0xFF6961),
        warningBackground: Color(hex: 0x3D3216),
        warningText: Color(hex: 0xFFD60A),
        positive: Color(hex: 0x30D158),
        border: Color(hex: 0x8E8E93),
        separator: Color.white.opacity(0.14),
        recording: Color(hex: 0x16304F)
    )
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

struct KeyCap: View {
    var text: String
    var palette: Palette
    var prominent = false

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(prominent ? palette.text : palette.secondary)
            .frame(minWidth: 18, minHeight: 18)
            .padding(.horizontal, 4)
            .background(palette.hover)
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

struct SirchrPlainButton: ButtonStyle {
    var primary: Bool
    var palette: Palette
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .padding(.horizontal, 14)
            .frame(minWidth: 72, minHeight: 28)
            .foregroundStyle(primary ? palette.onSelection : palette.text)
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(primary ? palette.selection : palette.border, lineWidth: 1)
            )
            .onHover { hovered = $0 }
    }

    private var fill: Color {
        if primary { return palette.selection }
        return hovered ? palette.hover : palette.window
    }
}
