import Foundation
import ServiceManagement

/// The login item, through `SMAppService`. No helper bundle and no shell script.
enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// The raw status, for the launch trace in debug builds.
    static var statusValue: Int { SMAppService.mainApp.status.rawValue }

    /// Returns false when macOS refuses, for example because the app is not in /Applications yet.
    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            NSLog("VidSink: login item failed: %@", error.localizedDescription)
            return false
        }
    }
}
