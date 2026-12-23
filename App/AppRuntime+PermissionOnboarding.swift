import AppKit
import SirchrCore

extension AppRuntime {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === settingsWindow else { return true }
        return attemptCloseSettings()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard (notification.object as? NSWindow) === settingsWindow else { return }
        refreshSettingsStatus()
    }

    func openPermissionOnboarding() {
        closeSearch(returnFocus: false)
        refreshSettingsStatus()
        permissionOnboarding.show(markInProgress: false)
    }

    func refreshPermissionGuideStatus() {
        refreshSettingsStatus()
    }

    func handlePermissionOnboarding(_ event: NSEvent) -> NSEvent? {
        guard event.type == .keyDown else { return event }
        if event.keyCode == KeyCode.escape.rawValue {
            permissionOnboarding.finish()
            return nil
        }
        return event
    }

    func wirePermissionOnboarding() {
        model.onPermissionOnboardingBack = { [weak self] in
            self?.model.permissionOnboarding.goBack()
        }
        model.onPermissionOnboardingContinue = { [weak self] in
            guard let self else { return }
            var draft = self.model.permissionOnboarding
            if draft.continueWithoutGrant() {
                self.permissionOnboarding.finish()
            } else {
                self.model.permissionOnboarding = draft
            }
        }
        model.onFinishPermissionOnboarding = { [weak self] in
            self?.permissionOnboarding.finish()
        }
        model.onOpenPermissionOnboarding = { [weak self] in
            self?.openPermissionOnboarding()
        }
    }

    func openSettingsIfRequested() {
        guard ProcessInfo.processInfo.environment["SIRCHR_OPEN_SETTINGS"] == "1" else { return }
        DispatchQueue.main.async { [weak self] in
            self?.openSettings()
        }
    }
}
