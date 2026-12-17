import ServiceManagement
import SirchrCore

struct LaunchAtLoginController {
    func currentState() -> LaunchAtLoginState {
        launchAtLoginState(from: Self.serviceStatus(SMAppService.mainApp.status))
    }

    func setEnabled(_ enabled: Bool) -> LaunchAtLoginState {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return currentState()
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    func openSystemSettingsLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private static func serviceStatus(_ status: SMAppService.Status) -> LaunchServiceStatus {
        switch status {
        case .enabled:
            return .enabled
        case .notRegistered:
            return .notRegistered
        case .requiresApproval:
            return .requiresApproval
        case .notFound:
            return .notFound
        @unknown default:
            return .notFound
        }
    }
}
