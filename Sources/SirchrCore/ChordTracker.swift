import Foundation

public struct ChordDecision: Equatable {
    public var swallow: Bool
    public var fire: Bool
    public var replay: Bool

    public static let pass = ChordDecision(swallow: false, fire: false, replay: false)
    public static let hold = ChordDecision(swallow: true, fire: false, replay: false)
    public static let fire = ChordDecision(swallow: true, fire: true, replay: false)
    public static let replay = ChordDecision(swallow: false, fire: false, replay: true)
}

public struct ChordTracker {
    public enum Kind: Equatable {
        case keyDown
        case keyUp
        case flagsChanged
        case timeout
    }

    public var shortcut: KeyShortcut
    private var down: Set<UInt16> = []
    private var pending: Set<UInt16> = []
    private var fired = false

    public init(shortcut: KeyShortcut) {
        self.shortcut = shortcut
    }

    public mutating func handle(
        _ kind: Kind,
        key: UInt16? = nil,
        modifiers: KeyModifiers = KeyModifiers(),
        isRepeat: Bool = false
    ) -> ChordDecision {
        switch kind {
        case .keyDown:
            guard let key else { return .pass }
            return handleDown(key, modifiers: modifiers, isRepeat: isRepeat)
        case .keyUp:
            guard let key else { return .pass }
            return handleUp(key)
        case .flagsChanged:
            return handleFlags(modifiers)
        case .timeout:
            return timeout()
        }
    }

    private mutating func handleDown(
        _ key: UInt16,
        modifiers: KeyModifiers,
        isRepeat: Bool
    ) -> ChordDecision {
        if !isRepeat {
            down.insert(key)
        }
        if isRepeat {
            return fired && shortcut.keySet.contains(key) ? .hold : .pass
        }
        if fired && shortcut.keySet.contains(key) {
            return .hold
        }
        let isChordKey = shortcut.matches(modifiers: modifiers) && shortcut.keySet.contains(key)
        if isChordKey && !fired {
            pending.insert(key)
            if pending == shortcut.keySet {
                pending.removeAll()
                fired = true
                return .fire
            }
            return .hold
        }
        if !pending.isEmpty {
            pending.removeAll()
            return .replay
        }
        return .pass
    }

    private mutating func handleUp(_ key: UInt16) -> ChordDecision {
        down.remove(key)
        if pending.contains(key) {
            pending.removeAll()
            return .replay
        }
        if fired && shortcut.keySet.contains(key) {
            if down.isDisjoint(with: shortcut.keySet) {
                fired = false
            }
            return .hold
        }
        return .pass
    }

    private mutating func handleFlags(_ modifiers: KeyModifiers) -> ChordDecision {
        if !shortcut.matches(modifiers: modifiers), !pending.isEmpty {
            pending.removeAll()
            return .replay
        }
        return .pass
    }

    private mutating func timeout() -> ChordDecision {
        guard !pending.isEmpty else { return .pass }
        pending.removeAll()
        return .replay
    }
}
