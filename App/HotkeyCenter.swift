import AppKit
import ApplicationServices
import Carbon
import SirchrCore

enum HotkeyInstallResult: Equatable {
    case installed
    case cleared
    case needsAccessibility
    case takenByOtherApp
    case failed
}

final class HotkeyCenter {
    var onFire: () -> Void = {}

    private var installed: KeyShortcut?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var tracker: ChordTracker?
    private var heldEvents: [CGEvent] = []
    private var timerGeneration = 0
    private var isReplaying = false
    private let signature: OSType = 0x53524348
    private let hotKeyTaken: OSStatus = -9878

    func install(_ shortcut: KeyShortcut?) -> HotkeyInstallResult {
        let previous = installed
        let result = apply(shortcut)
        if result == .takenByOtherApp || result == .failed {
            _ = apply(previous)
        }
        return result
    }

    func suspend() {
        removeHooks()
    }

    func resume() {
        guard let installed else { return }
        _ = apply(installed)
    }

    func retryPendingChord() -> Bool {
        guard let installed, installed.needsEventTap, tap == nil, AXIsProcessTrusted() else { return false }
        return apply(installed) == .installed
    }

    func promptAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    deinit {
        removeHooks()
    }

    private func apply(_ shortcut: KeyShortcut?) -> HotkeyInstallResult {
        removeHooks()
        guard let shortcut, !shortcut.keyCodes.isEmpty else {
            installed = nil
            return .cleared
        }
        let result = shortcut.keyCodes.count == 1 ? installCarbon(shortcut) : installTap(shortcut)
        if result == .installed || result == .needsAccessibility {
            installed = shortcut
        }
        return result
    }

    private func installCarbon(_ shortcut: KeyShortcut) -> HotkeyInstallResult {
        guard let keyCode = shortcut.keyCodes.first else { return .failed }
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        let installedHandler = InstallEventHandler(
            GetApplicationEventTarget(),
            HotkeyCenter.carbonCallback,
            1,
            &spec,
            pointer,
            &handler
        )
        guard installedHandler == noErr else { return .failed }
        let status = RegisterEventHotKey(
            UInt32(keyCode.rawValue),
            carbonModifiers(shortcut.modifiers),
            EventHotKeyID(signature: signature, id: 1),
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        if status == hotKeyTaken {
            removeHooks()
            return .takenByOtherApp
        }
        if status != noErr {
            removeHooks()
            return .failed
        }
        return .installed
    }

    private func installTap(_ shortcut: KeyShortcut) -> HotkeyInstallResult {
        guard AXIsProcessTrusted() else {
            tracker = ChordTracker(shortcut: shortcut)
            return .needsAccessibility
        }
        tracker = ChordTracker(shortcut: shortcut)
        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .default,
            eventsOfInterest: CGEventMask(mask),
            callback: HotkeyCenter.tapCallback,
            userInfo: pointer
        ) else {
            tracker = ChordTracker(shortcut: shortcut)
            return .needsAccessibility
        }
        tap = created
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0)
        tapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: created, enable: true)
        return .installed
    }

    private func removeHooks() {
        timerGeneration += 1
        heldEvents.removeAll()
        tracker = nil
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        if let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            self.tap = nil
        }
        if let tapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes)
            self.tapSource = nil
        }
    }

    private func carbonModifiers(_ modifiers: KeyModifiers) -> UInt32 {
        var flags: UInt32 = 0
        if modifiers.command { flags |= UInt32(cmdKey) }
        if modifiers.option { flags |= UInt32(optionKey) }
        if modifiers.control { flags |= UInt32(controlKey) }
        if modifiers.shift { flags |= UInt32(shiftKey) }
        return flags
    }

    private func handleTap(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> CGEvent? {
        if isReplaying { return event }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return event
        }
        guard var tracker else { return event }
        let modifiers = keyModifiers(event.flags)
        let key = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) == 1
        let kind = chordKind(type)
        let decision = tracker.handle(
            kind,
            key: type == .flagsChanged ? nil : key,
            modifiers: modifiers,
            isRepeat: isRepeat
        )
        self.tracker = tracker
        if decision.replay {
            replay(heldEvents, before: event, proxy: proxy)
            heldEvents.removeAll()
            cancelTimer()
            return nil
        }
        if decision.fire {
            heldEvents.removeAll()
            cancelTimer()
            DispatchQueue.main.async { [weak self] in self?.onFire() }
        } else if decision.swallow, type == .keyDown, !isRepeat, let copy = event.copy() {
            let startsHold = heldEvents.isEmpty
            heldEvents.append(copy)
            if startsHold { armTimer() }
        }
        return decision.swallow ? nil : event
    }

    private func replay(_ events: [CGEvent], before current: CGEvent, proxy: CGEventTapProxy) {
        for event in events {
            CGEvent.tapPostEvent(proxy, event)
        }
        CGEvent.tapPostEvent(proxy, current)
    }

    private func armTimer() {
        timerGeneration += 1
        let token = timerGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            self?.timeout(token: token)
        }
    }

    private func cancelTimer() {
        timerGeneration += 1
    }

    private func timeout(token: Int) {
        guard token == timerGeneration, var tracker else { return }
        let decision = tracker.handle(.timeout)
        self.tracker = tracker
        guard decision.replay else { return }
        let events = heldEvents
        heldEvents.removeAll()
        isReplaying = true
        for event in events {
            event.post(tap: .cgAnnotatedSessionEventTap)
        }
        isReplaying = false
    }

    private func chordKind(_ type: CGEventType) -> ChordTracker.Kind {
        switch type {
        case .keyDown: return .keyDown
        case .keyUp: return .keyUp
        case .flagsChanged: return .flagsChanged
        default: return .flagsChanged
        }
    }

    private func keyModifiers(_ flags: CGEventFlags) -> KeyModifiers {
        KeyModifiers(
            control: flags.contains(.maskControl),
            option: flags.contains(.maskAlternate),
            shift: flags.contains(.maskShift),
            command: flags.contains(.maskCommand)
        )
    }

    private static let carbonCallback: EventHandlerProcPtr = { _, _, userData in
        guard let userData else { return noErr }
        let center = Unmanaged<HotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
        DispatchQueue.main.async {
            center.onFire()
        }
        return noErr
    }

    private static let tapCallback: CGEventTapCallBack = { proxy, type, event, userInfo in
        guard let userInfo else { return Unmanaged.passUnretained(event) }
        let center = Unmanaged<HotkeyCenter>.fromOpaque(userInfo).takeUnretainedValue()
        if let kept = center.handleTap(proxy: proxy, type: type, event: event) {
            return Unmanaged.passUnretained(kept)
        }
        return nil
    }
}
