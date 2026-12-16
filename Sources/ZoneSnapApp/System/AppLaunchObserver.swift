import AppKit
import Foundation

/// Observes application launches so that remembered apps automatically snap into their
/// reserved zones once their first standard window appears, while brand-new unremembered apps
/// remain untouched for the user to position manually.
@MainActor
final class AppLaunchObserver {
    var onAppLaunched: ((NSRunningApplication) -> Void)?

    private var launchObserver: NSObjectProtocol?

    init() {
        launchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            Task { @MainActor [weak self] in
                self?.onAppLaunched?(app)
            }
        }
    }

    deinit {
        if let launchObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(launchObserver)
        }
    }
}
