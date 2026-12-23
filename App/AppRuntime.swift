import AppKit
import SirchrCore
import SwiftUI

final class SearchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppRuntime: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static weak var shared: AppRuntime?

    let model = AppModel.shared
    private let hotkeys = HotkeyCenter()
    private let launchAtLogin = LaunchAtLoginController()
    private let updater: AppUpdater
    private let monitor: PasteboardMonitor
    private let searchPanel: SearchPanel
    let settingsWindow: NSWindow
    let permissionOnboarding: PermissionOnboardingWindow
    private var localKeys: Any?
    private var localMouse: Any?
    private var globalMouse: Any?
    private var trustTimer: Timer?
    private var chordKeys: [KeyCode] = []
    private var recordingModifiers = KeyModifiers()
    private var settingsResizeScheduled = false
    private var pendingSettingsHeight: CGFloat = 0
    private var menuTracking = false
    private var ignoreSearchCloseUntil = Date.distantPast
    private var menuObservers: [NSObjectProtocol] = []

    private static let modifierKeyCodes: Set<UInt16> = [
        0x36, 0x37, 0x38, 0x39, 0x3A, 0x3B, 0x3C, 0x3D, 0x3E, 0x3F
    ]
    private static let comma = KeyCode(rawValue: 0x2B)
    private static let promptDefaultsKey = "didPromptAccessibility"

    override init() {
        updater = AppUpdater(model: model)
        monitor = PasteboardMonitor(history: model.history)
        searchPanel = SearchPanel(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 500),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        settingsWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsMetrics.width, height: 240),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        permissionOnboarding = PermissionOnboardingWindow(model: model)
        super.init()
        AppRuntime.shared = self
        refreshSettingsStatus()
        configureSearchPanel()
        configureSettingsWindow()
        wireModel()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model.apps = AppIndex.load()
        model.accessibilityTrusted = Accessibility.isTrusted
        monitor.onBlocked = { [weak self] blocked in
            DispatchQueue.main.async {
                self?.model.clipboardBlocked = blocked
            }
        }
        monitor.start()
        hotkeys.onFire = { [weak self] in
            self?.toggleSearch()
        }
        let saved = model.shortcutDraft.saved
        _ = hotkeys.install(saved)
        refreshSettingsStatus()
        permissionOnboarding.presentFromLaunch()
        if saved?.needsEventTap == true,
           !Accessibility.isTrusted,
           !permissionOnboarding.isVisible,
           !UserDefaults.standard.bool(forKey: Self.promptDefaultsKey) {
            UserDefaults.standard.set(true, forKey: Self.promptDefaultsKey)
            hotkeys.promptAccessibility()
        }
        installMonitors()
        observeMenus()
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
            Task { @MainActor in
                AppRuntime.shared?.refreshTrust()
            }
        }
        if ProcessInfo.processInfo.environment["SIRCHR_OPEN_SETTINGS"] == "1" {
            DispatchQueue.main.async { [weak self] in
                self?.openSettings()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
        trustTimer?.invalidate()
        menuObservers.forEach(NotificationCenter.default.removeObserver)
        menuObservers.removeAll()
    }

    func toggleSearch() {
        if searchPanel.isVisible {
            closeSearch(returnFocus: true)
            return
        }
        rememberPreviousApp()
        model.apps = AppIndex.load()
        model.accessibilityTrusted = Accessibility.isTrusted
        model.prepareForOpen()
        placeSearchPanel()
        searchPanel.orderFrontRegardless()
        searchPanel.makeKey()
        NSApp.activate(ignoringOtherApps: true)
    }

    func openSettings() {
        closeSearch(returnFocus: false)
        model.settingsTab = .general
        refreshSettingsStatus()
        settingsWindow.contentView?.layoutSubtreeIfNeeded()
        applySettingsHeight(currentSettingsHeight())
        settingsWindow.center()
        settingsWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func promptAccessibility() {
        hotkeys.promptAccessibility()
        refreshSettingsStatus()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard (notification.object as? NSWindow) === searchPanel else { return }
        guard !model.pastePermissionVisible, !model.copyFailedVisible else { return }
        guard !menuHoldsSearchOpen else { return }
        closeSearch(returnFocus: false)
    }

    private func configureSearchPanel() {
        searchPanel.level = .statusBar
        searchPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        searchPanel.isFloatingPanel = true
        searchPanel.isOpaque = false
        searchPanel.backgroundColor = .clear
        searchPanel.hasShadow = true
        searchPanel.isMovable = false
        searchPanel.hidesOnDeactivate = false
        searchPanel.becomesKeyOnlyIfNeeded = false
        searchPanel.delegate = self
        let host = NSHostingView(rootView: SearchRootView(model: model))
        host.frame = NSRect(x: 0, y: 0, width: 780, height: 500)
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        searchPanel.contentView = host
    }

    private func configureSettingsWindow() {
        settingsWindow.title = "설정"
        settingsWindow.isReleasedWhenClosed = false
        settingsWindow.delegate = self
        let host = NSHostingView(rootView: SettingsView(model: model) { [weak self] height in
            self?.resizeSettings(to: height)
        })
        host.sizingOptions = [.standardBounds, .intrinsicContentSize]
        settingsWindow.contentView = host
    }

    private func currentSettingsHeight() -> CGFloat {
        guard let host = settingsWindow.contentView as? NSHostingView<SettingsView> else {
            return pendingSettingsHeight
        }
        let intrinsic = host.intrinsicContentSize.height
        if intrinsic > 1, intrinsic < 10_000 { return intrinsic }
        let fitted = host.fittingSize.height
        if fitted > 1, fitted < 10_000 { return fitted }
        return pendingSettingsHeight
    }

    private func resizeSettings(to measured: CGFloat) {
        pendingSettingsHeight = measured
        guard !settingsResizeScheduled else { return }
        settingsResizeScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.settingsResizeScheduled = false
            self.applySettingsHeight(self.pendingSettingsHeight)
        }
    }

    private func applySettingsHeight(_ measured: CGFloat) {
        let height = ceil(measured)
        guard height > 1 else { return }
        let content = settingsWindow.contentRect(forFrameRect: settingsWindow.frame)
        let width = SettingsMetrics.width
        guard abs(content.height - height) > 0.5 || abs(content.width - width) > 0.5 else { return }
        let next = NSSize(width: width, height: height)
        if settingsWindow.isVisible {
            var frame = settingsWindow.frameRect(forContentRect: NSRect(origin: .zero, size: next))
            frame.origin.x = settingsWindow.frame.origin.x
            frame.origin.y = settingsWindow.frame.maxY - frame.height
            settingsWindow.setFrame(frame, display: true)
        } else {
            settingsWindow.setContentSize(next)
        }
    }

    private func wireModel() {
        model.perform = { [weak self] hit, paste in
            self?.activate(hit, paste: paste)
        }
        model.deleteClipboard = { [weak self] record in
            try? self?.model.history.remove(id: record.id)
        }
        model.togglePin = { [weak self] record in
            try? self?.model.history.togglePin(id: record.id)
        }
        model.clearHistory = { [weak self] in
            self?.confirmClearHistory()
        }
        model.onSaveSettings = { [weak self] in
            self?.saveSettings()
        }
        model.onCancelSettings = { [weak self] in
            guard let self else { return }
            if self.attemptCloseSettings() {
                self.settingsWindow.orderOut(nil)
            }
        }
        model.onDiscardSettings = { [weak self] in
            guard let self else { return }
            self.model.updateDraft { $0.discardChanges() }
            self.settingsWindow.orderOut(nil)
        }
        model.onBeginRecording = { [weak self] in
            self?.beginRecording()
        }
        model.onPromptAccessibility = { [weak self] in
            self?.promptAccessibility()
        }
        model.onToggleLaunchAtLogin = { [weak self] enabled in
            self?.setLaunchAtLogin(enabled)
        }
        model.onOpenLoginItemsSettings = { [weak self] in
            self?.launchAtLogin.openSystemSettingsLoginItems()
        }
        model.onRequestPermission = { [weak self] kind in
            self?.requestPermission(kind)
        }
        model.onOpenPasteboardSettings = {
            PasteService.open(urlString: SystemLinks.pasteboardPrivacy)
        }
        model.onDismissPastePermission = { [weak self] openPrivacy in
            guard let self else { return }
            self.model.pastePermissionVisible = false
            self.closeSearch(returnFocus: !openPrivacy)
            if openPrivacy {
                PasteService.open(urlString: SystemLinks.accessibilityPrivacy)
            }
        }
        model.onDismissCopyFailed = { [weak self] in
            self?.model.copyFailedVisible = false
        }
        model.onCheckForUpdates = { [weak self] in
            self?.updater.checkForUpdates()
        }
        wirePermissionOnboarding()
    }

    private func installMonitors() {
        localKeys = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self else { return event }
            return self.routeKey(event)
        }
        localMouse = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            self?.noteMouse(event, outsideApp: false)
            return event
        }
        globalMouse = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.noteMouse(nil, outsideApp: true)
        }
    }

    private func routeKey(_ event: NSEvent) -> NSEvent? {
        if searchPanel.isKeyWindow { return handleSearch(event) }
        if settingsWindow.isKeyWindow { return handleSettings(event) }
        if permissionOnboarding.isKeyWindow { return handlePermissionOnboarding(event) }
        return event
    }

    private func noteMouse(_ event: NSEvent?, outsideApp: Bool) {
        guard searchPanel.isVisible, !model.pastePermissionVisible, !model.copyFailedVisible else { return }
        guard !menuHoldsSearchOpen else { return }
        if outsideApp {
            closeSearch(returnFocus: false)
            return
        }
        if event?.window !== searchPanel {
            closeSearch(returnFocus: false)
        }
    }

    private var menuHoldsSearchOpen: Bool {
        menuTracking || Date() < ignoreSearchCloseUntil
    }

    private func observeMenus() {
        let center = NotificationCenter.default
        menuObservers.append(center.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.menuTracking = true
            }
        })
        menuObservers.append(center.addObserver(
            forName: NSMenu.didEndTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.menuTracking = false
                // The click that chooses or dismisses the menu can arrive as the menu window closes.
                self.ignoreSearchCloseUntil = Date().addingTimeInterval(0.35)
                if self.searchPanel.isVisible {
                    self.searchPanel.makeKey()
                }
            }
        })
    }

    private func handleSearch(_ event: NSEvent) -> NSEvent? {
        guard event.type == .keyDown else { return event }
        let code = event.keyCode
        if model.pastePermissionVisible {
            if code == KeyCode.escape.rawValue || code == KeyCode.return.rawValue {
                model.onDismissPastePermission(false)
            }
            return nil
        }
        if model.copyFailedVisible {
            if code == KeyCode.escape.rawValue || code == KeyCode.return.rawValue {
                model.onDismissCopyFailed()
            }
            return nil
        }
        if handleSearchCommand(code, event) { return nil }
        if handleSearchNavigation(code, event) { return nil }
        return event
    }

    private func handleSearchCommand(_ code: UInt16, _ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.command),
              !flags.contains(.option),
              !flags.contains(.control),
              !flags.contains(.shift) else { return false }
        switch code {
        case KeyCode.one.rawValue:
            model.scope = .all
        case KeyCode.two.rawValue:
            model.scope = .clipboard
        case KeyCode.three.rawValue:
            model.scope = .appsAndSettings
        case Self.comma.rawValue:
            openSettings()
        case KeyCode.delete.rawValue:
            if case .clipboard(let record) = model.selectedHit {
                model.deleteClipboard(record)
            }
        case KeyCode.p.rawValue:
            if case .clipboard(let record) = model.selectedHit {
                model.togglePin(record)
            }
        case KeyCode.c.rawValue:
            return SearchClipboardCopy.copyIfNeeded(model: model, panel: searchPanel)
        default:
            return false
        }
        return true
    }

    private func handleSearchNavigation(_ code: UInt16, _ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let command = flags.contains(.command)
        let option = flags.contains(.option)
        let control = flags.contains(.control)
        if code == KeyCode.escape.rawValue && !command && !option && !control {
            switch EscapeRouting.action(for: model.query) {
            case .clearQuery:
                model.query = ""
            case .close:
                closeSearch(returnFocus: true)
            }
            return true
        }
        if code == KeyCode.upArrow.rawValue && !command {
            model.moveSelection(by: -1)
            return true
        }
        if code == KeyCode.downArrow.rawValue && !command {
            model.moveSelection(by: 1)
            return true
        }
        if code == KeyCode.tab.rawValue && !command && !option && !control {
            model.focusTarget = model.focusTarget == .query ? .scope : .query
            return true
        }
        if model.focusTarget == .scope && !command && !option && !control {
            if code == KeyCode.leftArrow.rawValue {
                model.scope = SearchNavigation.cycle(model.scope, by: -1)
                return true
            }
            if code == KeyCode.rightArrow.rawValue {
                model.scope = SearchNavigation.cycle(model.scope, by: 1)
                return true
            }
        }
        if code == KeyCode.return.rawValue && !command && !control {
            if let hit = model.selectedHit {
                if option {
                    if case .clipboard = hit { model.perform(hit, true) }
                } else {
                    model.perform(hit, false)
                }
            }
            return true
        }
        return false
    }

    private func handleSettings(_ event: NSEvent) -> NSEvent? {
        if model.shortcutDraft.isRecording {
            if event.type == .keyDown { recordingKeyDown(event) }
            if event.type == .keyUp { recordingKeyUp(event) }
            return nil
        }
        guard event.type == .keyDown else { return event }
        let code = event.keyCode
        if model.shortcutDraft.isConfirmingClose {
            if code == KeyCode.escape.rawValue {
                model.updateDraft { $0.continueEditing() }
            } else if code == KeyCode.return.rawValue, model.shortcutDraft.canSave {
                saveSettings()
            }
            return nil
        }
        if code == KeyCode.escape.rawValue {
            if attemptCloseSettings() {
                settingsWindow.orderOut(nil)
            }
            return nil
        }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let plain = !flags.contains(.command) && !flags.contains(.option) && !flags.contains(.control)
        if plain && model.recorderFocused && (code == KeyCode.space.rawValue || code == KeyCode.return.rawValue) {
            beginRecording()
            return nil
        }
        return event
    }

    private func activate(_ hit: SearchHit, paste: Bool) {
        switch hit {
        case .clipboard(let record):
            copyClipboard(record, paste: paste)
        case .app(let app):
            closeSearch(returnFocus: false)
            let url = URL(fileURLWithPath: app.path)
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in }
        case .settings(let pane):
            closeSearch(returnFocus: false)
            PasteService.open(urlString: pane.url)
        }
    }

    private func copyClipboard(_ record: ClipboardRecord, paste: Bool) {
        guard PasteService.write(record, history: model.history, monitor: monitor) else {
            model.copyFailedVisible = true
            return
        }
        if paste && !Accessibility.isTrusted {
            model.pastePermissionVisible = true
            return
        }
        let previous = model.previousApp
        closeSearch(returnFocus: false)
        previous?.activate(options: [.activateIgnoringOtherApps])
        guard paste else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            PasteService.sendCommandV()
        }
    }

    private func beginRecording() {
        guard !model.shortcutDraft.isRecording else { return }
        chordKeys.removeAll()
        recordingModifiers = KeyModifiers()
        hotkeys.suspend()
        model.updateDraft { $0.beginRecording() }
    }

    private func recordingKeyDown(_ event: NSEvent) {
        if event.isARepeat { return }
        let code = event.keyCode
        if Self.modifierKeyCodes.contains(code) { return }
        if code == KeyCode.escape.rawValue {
            cancelRecording()
            return
        }
        let mods = keyModifiers(event)
        let bareDelete = code == KeyCode.delete.rawValue && !mods.hasRequired && !mods.shift
        if bareDelete {
            chordKeys.removeAll()
            model.updateDraft { $0.clear() }
            hotkeys.resume()
            return
        }
        if !mods.hasRequired && chordKeys.isEmpty {
            let label = KeyCode(rawValue: code).symbol
            chordKeys.removeAll()
            model.updateDraft { $0.receiveBareKey(label) }
            hotkeys.resume()
            return
        }
        recordingModifiers = union(recordingModifiers, mods)
        let key = KeyCode(rawValue: code)
        if !chordKeys.contains(key) {
            chordKeys.append(key)
        }
    }

    private func recordingKeyUp(_ event: NSEvent) {
        guard chordKeys.contains(where: { $0.rawValue == event.keyCode }) else { return }
        let shortcut = KeyShortcut(modifiers: recordingModifiers, keyCodes: chordKeys)
        chordKeys.removeAll()
        model.updateDraft { $0.receive(shortcut) }
        hotkeys.resume()
    }

    private func cancelRecording() {
        chordKeys.removeAll()
        model.updateDraft { $0.cancelRecording() }
        hotkeys.resume()
    }

    @discardableResult
    func attemptCloseSettings() -> Bool {
        let wasRecording = model.shortcutDraft.isRecording
        var shouldClose = false
        model.updateDraft { draft in
            shouldClose = draft.requestClose()
        }
        if wasRecording { hotkeys.resume() }
        return shouldClose
    }

    private func saveSettings() {
        guard model.shortcutDraft.canSave else { return }
        model.accessibilityTrusted = Accessibility.isTrusted
        let draft = model.shortcutDraft.draft
        switch hotkeys.install(draft) {
        case .installed, .cleared:
            model.persistShortcut(draft)
            model.updateDraft { $0.markSaved() }
            settingsWindow.orderOut(nil)
        case .needsAccessibility:
            model.persistShortcut(draft)
            model.updateDraft { $0.markSaved() }
            hotkeys.promptAccessibility()
            model.accessibilityTrusted = Accessibility.isTrusted
        case .takenByOtherApp, .failed:
            model.updateDraft {
                $0.noteOtherAppConflict()
                $0.continueEditing()
            }
        }
    }

    func confirmClearHistory() {
        guard model.history.hasUnpinnedRecords else { return }
        closeSearch(returnFocus: false)
        let alert = NSAlert()
        alert.messageText = "기록을 비울까요?"
        alert.informativeText = "고정한 항목은 남고, 나머지 클립보드 기록과 이미지 파일은 지워져요."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "비우기")
        alert.addButton(withTitle: "취소")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        try? model.history.clearUnpinned()
    }

    func closeSearch(returnFocus: Bool) {
        guard searchPanel.isVisible else { return }
        searchPanel.orderOut(nil)
        if returnFocus {
            model.previousApp?.activate(options: [.activateIgnoringOtherApps])
        }
    }

    private func rememberPreviousApp() {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            model.previousApp = front
        }
    }

    private func placeSearchPanel() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return }
        let size = searchPanel.frame.size
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.maxY - visible.height * 0.18 - size.height
        )
        searchPanel.setFrameOrigin(origin)
    }

    private func refreshTrust() {
        refreshSettingsStatus()
        guard hotkeys.retryPendingChord() else { return }
        model.accessibilityTrusted = true
        refreshSettingsStatus()
    }

    func refreshSettingsStatus() {
        let trusted = Accessibility.isTrusted
        if model.accessibilityTrusted != trusted {
            model.accessibilityTrusted = trusted
        }
        let permissions = PermissionStatus.current()
        if model.permissions != permissions {
            model.permissions = permissions
        }
        let launch = launchAtLogin.currentState()
        if model.launchAtLoginState != launch {
            model.launchAtLoginState = launch
            model.launchAtLoginError = nil
        }
        if case .unavailable(let message) = launch, model.launchAtLoginError == nil {
            model.launchAtLoginError = message
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let state = launchAtLogin.setEnabled(enabled)
        guard case .unavailable(let message) = state else {
            model.launchAtLoginState = state
            model.launchAtLoginError = nil
            return
        }
        let live = launchAtLogin.currentState()
        model.launchAtLoginState = live
        if case .requiresApproval = live {
            model.launchAtLoginError = nil
        } else {
            model.launchAtLoginError = message
        }
    }

    private func requestPermission(_ kind: PermissionKind) {
        switch kind {
        case .accessibility:
            hotkeys.promptAccessibility()
            PasteService.open(urlString: SystemLinks.accessibilityPrivacy)
        case .pasteboard:
            PasteService.open(urlString: SystemLinks.pasteboardPrivacy)
        }
        refreshSettingsStatus()
    }

    private func keyModifiers(_ event: NSEvent) -> KeyModifiers {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return KeyModifiers(
            control: flags.contains(.control),
            option: flags.contains(.option),
            shift: flags.contains(.shift),
            command: flags.contains(.command)
        )
    }

    private func union(_ lhs: KeyModifiers, _ rhs: KeyModifiers) -> KeyModifiers {
        KeyModifiers(
            control: lhs.control || rhs.control,
            option: lhs.option || rhs.option,
            shift: lhs.shift || rhs.shift,
            command: lhs.command || rhs.command
        )
    }
}
