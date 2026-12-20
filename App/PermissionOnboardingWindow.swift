import AppKit
import SirchrCore
import SwiftUI

@MainActor
final class PermissionOnboardingWindow: NSObject, NSWindowDelegate {
    static let finishedKey = "didFinishPermissionOnboarding"
    static let inProgressKey = "permissionOnboardingInProgress"

    private let model: AppModel
    private let window: NSWindow
    private var resizeScheduled = false
    private var pendingHeight: CGFloat = 0
    var onClosed: () -> Void = {}

    var isVisible: Bool { window.isVisible }
    var isKeyWindow: Bool { window.isKeyWindow }

    init(model: AppModel) {
        self.model = model
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: PermissionOnboardingMetrics.width, height: 320),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "권한 안내"
        window.isReleasedWhenClosed = false
        window.delegate = self
        let host = NSHostingView(rootView: PermissionOnboardingView(model: model) { [weak self] height in
            self?.resize(to: height)
        })
        host.sizingOptions = [.standardBounds, .intrinsicContentSize]
        window.contentView = host
    }

    func presentFromLaunch() {
        let decision = permissionOnboardingLaunchDecision(currentLaunchState())
        switch decision {
        case .show:
            show(markInProgress: true)
        case .skipAndMarkFinished:
            markFinished()
        case .skip:
            break
        }
    }

    func show(markInProgress: Bool) {
        model.permissionOnboarding = PermissionOnboardingDraft()
        if markInProgress {
            UserDefaults.standard.set(true, forKey: Self.inProgressKey)
        }
        window.contentView?.layoutSubtreeIfNeeded()
        applyHeight(currentHeight())
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func finish() {
        markFinished()
        window.orderOut(nil)
        onClosed()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === window else { return true }
        finish()
        return false
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard (notification.object as? NSWindow) === window else { return }
        AppRuntime.shared?.refreshPermissionGuideStatus()
    }

    private func currentLaunchState() -> PermissionOnboardingLaunchState {
        let defaults = UserDefaults.standard
        return PermissionOnboardingLaunchState(
            finished: defaults.bool(forKey: Self.finishedKey),
            inProgress: defaults.bool(forKey: Self.inProgressKey),
            savedShortcutPresent: defaults.object(forKey: AppModel.shortcutDefaultsKey) != nil,
            didPromptAccessibility: defaults.bool(forKey: "didPromptAccessibility"),
            historyDirectoryExisted: model.historyDirectoryExistedAtLaunch
        )
    }

    private func markFinished() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: Self.finishedKey)
        defaults.set(false, forKey: Self.inProgressKey)
    }

    private func currentHeight() -> CGFloat {
        guard let host = window.contentView as? NSHostingView<PermissionOnboardingView> else {
            return pendingHeight
        }
        let intrinsic = host.intrinsicContentSize.height
        if intrinsic > 1, intrinsic < 10_000 { return intrinsic }
        let fitted = host.fittingSize.height
        if fitted > 1, fitted < 10_000 { return fitted }
        return pendingHeight
    }

    private func resize(to measured: CGFloat) {
        pendingHeight = measured
        guard !resizeScheduled else { return }
        resizeScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.resizeScheduled = false
            self.applyHeight(self.pendingHeight)
        }
    }

    private func applyHeight(_ measured: CGFloat) {
        let height = ceil(measured)
        guard height > 1 else { return }
        let content = window.contentRect(forFrameRect: window.frame)
        let width = PermissionOnboardingMetrics.width
        guard abs(content.height - height) > 0.5 || abs(content.width - width) > 0.5 else { return }
        let next = NSSize(width: width, height: height)
        if window.isVisible {
            var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: next))
            frame.origin.x = window.frame.origin.x
            frame.origin.y = window.frame.maxY - frame.height
            window.setFrame(frame, display: true)
        } else {
            window.setContentSize(next)
        }
    }
}
