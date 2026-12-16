import AppKit
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: ZoneSnapCoordinator!
    private var editorController: LayoutEditorWindowController!
    private var memoryController: MemoryInspectorWindowController!
    private var settingsController: SettingsWindowController!
    private var statusBarController: StatusBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        coordinator = ZoneSnapCoordinator()
        editorController = LayoutEditorWindowController(coordinator: coordinator)
        memoryController = MemoryInspectorWindowController(coordinator: coordinator)
        settingsController = SettingsWindowController(coordinator: coordinator)
        statusBarController = StatusBarController(
            coordinator: coordinator,
            editorController: editorController,
            memoryController: memoryController,
            settingsController: settingsController
        )

        coordinator.onRequestOpenEditor = { [weak self] in
            self?.editorController.open()
        }

        coordinator.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.stop()
    }
}
