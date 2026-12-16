import Foundation

public struct KeyModifiers: Equatable, Codable {
    public var control: Bool
    public var option: Bool
    public var shift: Bool
    public var command: Bool

    public init(
        control: Bool = false, option: Bool = false, shift: Bool = false, command: Bool = false
    ) {
        self.control = control
        self.option = option
        self.shift = shift
        self.command = command
    }

    public var hasRequired: Bool { control || option || command }

    public var symbols: [String] {
        var parts: [String] = []
        if control { parts.append("⌃") }
        if option { parts.append("⌥") }
        if shift { parts.append("⇧") }
        if command { parts.append("⌘") }
        return parts
    }

    public static let commandOnly = KeyModifiers(command: true)
}

public struct KeyCode: Hashable, Codable {
    public var rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    public var symbol: String {
        KeyCode.symbols[rawValue] ?? String(format: "0x%02X", rawValue)
    }

    public static let a = KeyCode(rawValue: 0x00)
    public static let s = KeyCode(rawValue: 0x01)
    public static let d = KeyCode(rawValue: 0x02)
    public static let f = KeyCode(rawValue: 0x03)
    public static let h = KeyCode(rawValue: 0x04)
    public static let g = KeyCode(rawValue: 0x05)
    public static let z = KeyCode(rawValue: 0x06)
    public static let x = KeyCode(rawValue: 0x07)
    public static let c = KeyCode(rawValue: 0x08)
    public static let v = KeyCode(rawValue: 0x09)
    public static let b = KeyCode(rawValue: 0x0B)
    public static let q = KeyCode(rawValue: 0x0C)
    public static let w = KeyCode(rawValue: 0x0D)
    public static let e = KeyCode(rawValue: 0x0E)
    public static let r = KeyCode(rawValue: 0x0F)
    public static let y = KeyCode(rawValue: 0x10)
    public static let t = KeyCode(rawValue: 0x11)
    public static let one = KeyCode(rawValue: 0x12)
    public static let two = KeyCode(rawValue: 0x13)
    public static let three = KeyCode(rawValue: 0x14)
    public static let four = KeyCode(rawValue: 0x15)
    public static let six = KeyCode(rawValue: 0x16)
    public static let five = KeyCode(rawValue: 0x17)
    public static let nine = KeyCode(rawValue: 0x19)
    public static let seven = KeyCode(rawValue: 0x1A)
    public static let eight = KeyCode(rawValue: 0x1C)
    public static let zero = KeyCode(rawValue: 0x1D)
    public static let o = KeyCode(rawValue: 0x1F)
    public static let u = KeyCode(rawValue: 0x20)
    public static let i = KeyCode(rawValue: 0x22)
    public static let p = KeyCode(rawValue: 0x23)
    public static let `return` = KeyCode(rawValue: 0x24)
    public static let l = KeyCode(rawValue: 0x25)
    public static let j = KeyCode(rawValue: 0x26)
    public static let k = KeyCode(rawValue: 0x28)
    public static let n = KeyCode(rawValue: 0x2D)
    public static let m = KeyCode(rawValue: 0x2E)
    public static let tab = KeyCode(rawValue: 0x30)
    public static let space = KeyCode(rawValue: 0x31)
    public static let grave = KeyCode(rawValue: 0x32)
    public static let delete = KeyCode(rawValue: 0x33)
    public static let escape = KeyCode(rawValue: 0x35)
    public static let leftArrow = KeyCode(rawValue: 0x7B)
    public static let rightArrow = KeyCode(rawValue: 0x7C)
    public static let downArrow = KeyCode(rawValue: 0x7D)
    public static let upArrow = KeyCode(rawValue: 0x7E)

    public static func from(rawValue: UInt16) -> KeyCode {
        KeyCode(rawValue: rawValue)
    }

    private static let symbols: [UInt16: String] = [
        0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H", 0x05: "G",
        0x06: "Z", 0x07: "X", 0x08: "C", 0x09: "V", 0x0B: "B", 0x0C: "Q",
        0x0D: "W", 0x0E: "E", 0x0F: "R", 0x10: "Y", 0x11: "T", 0x12: "1",
        0x13: "2", 0x14: "3", 0x15: "4", 0x16: "6", 0x17: "5", 0x18: "=",
        0x19: "9", 0x1A: "7", 0x1B: "-", 0x1C: "8", 0x1D: "0", 0x1E: "]",
        0x1F: "O", 0x20: "U", 0x21: "[", 0x22: "I", 0x23: "P", 0x24: "↩",
        0x25: "L", 0x26: "J", 0x27: "'", 0x28: "K", 0x29: ";", 0x2A: "\\",
        0x2B: ",", 0x2C: "/", 0x2D: "N", 0x2E: "M", 0x2F: ".", 0x30: "⇥",
        0x31: "Space", 0x32: "`", 0x33: "⌫", 0x35: "⎋",
        0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5",
        0x61: "F6", 0x62: "F7", 0x64: "F8", 0x65: "F9", 0x6D: "F10",
        0x67: "F11", 0x6F: "F12",
        0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑"
    ]
}

public enum ShortcutIssue: Equatable {
    case missingModifier
    case systemConflict(feature: String)
    case otherAppConflict
}

public struct KeyShortcut: Equatable, Codable {
    public var modifiers: KeyModifiers
    public var keyCodes: [KeyCode]

    public init(modifiers: KeyModifiers, keyCodes: [KeyCode]) {
        self.modifiers = modifiers
        self.keyCodes = keyCodes
    }

    public static let defaultOpen = KeyShortcut(
        modifiers: KeyModifiers(option: true), keyCodes: [.space]
    )

    public var keySet: Set<UInt16> { Set(keyCodes.map(\.rawValue)) }

    public var needsEventTap: Bool { keyCodes.count > 1 }

    public var symbols: [String] { modifiers.symbols + keyCodes.map(\.symbol) }

    public var inlineName: String {
        var result = modifiers.symbols.joined()
        for code in keyCodes {
            let symbol = code.symbol
            if symbol.count > 1, let last = result.last, last.isLetter {
                result.append(" ")
            }
            result.append(symbol)
        }
        return result
    }

    public func matches(modifiers other: KeyModifiers) -> Bool {
        modifiers == other
    }

    public static func validate(_ shortcut: KeyShortcut?) -> ShortcutIssue? {
        guard let shortcut else { return nil }
        if shortcut.keyCodes.isEmpty || !shortcut.modifiers.hasRequired {
            return .missingModifier
        }
        if let feature = SystemShortcutCatalog.feature(matching: shortcut) {
            return .systemConflict(feature: feature)
        }
        return nil
    }
}

public struct StoredOpenShortcut: Codable, Equatable {
    public var cleared: Bool
    public var shortcut: KeyShortcut?

    public static func storing(_ shortcut: KeyShortcut?) -> StoredOpenShortcut {
        if let shortcut {
            return StoredOpenShortcut(cleared: false, shortcut: shortcut)
        }
        return StoredOpenShortcut(cleared: true, shortcut: nil)
    }

    public var resolved: KeyShortcut? {
        cleared ? nil : (shortcut ?? .defaultOpen)
    }
}

public enum ShortcutDefaults {
    public static func decode(_ data: Data?) -> KeyShortcut? {
        guard let data, !data.isEmpty else { return .defaultOpen }
        guard let stored = try? JSONDecoder().decode(StoredOpenShortcut.self, from: data) else {
            return .defaultOpen
        }
        return stored.resolved
    }

    public static func encode(_ shortcut: KeyShortcut?) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(StoredOpenShortcut.storing(shortcut))) ?? Data()
    }
}
