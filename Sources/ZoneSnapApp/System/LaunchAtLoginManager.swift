import Foundation
import ServiceManagement

/// Manages macOS Login Item registration via `SMAppService`.
enum LaunchAtLoginManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            // Expected when running directly via `swift run` instead of a bundled `.app`
            fputs("[ZoneSnap] Launch at login update skipped: \(error.localizedDescription)\n", stderr)
            return false
        }
    }
}
