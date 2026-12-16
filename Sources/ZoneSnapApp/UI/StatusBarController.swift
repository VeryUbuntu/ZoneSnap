import AppKit
import Foundation
import ZoneSnapCore

/// Menu bar status item and dynamically populated NSMenu.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu: NSMenu
    private let coordinator: ZoneSnapCoordinator
    private let editorController: LayoutEditorWindowController
    private let memoryController: MemoryInspectorWindowController
    private let settingsController: SettingsWindowController

    init(
        coordinator: ZoneSnapCoordinator,
        editorController: LayoutEditorWindowController,
        memoryController: MemoryInspectorWindowController,
        settingsController: SettingsWindowController
    ) {
        self.coordinator = coordinator
        self.editorController = editorController
        self.memoryController = memoryController
        self.settingsController = settingsController
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.menu = NSMenu()
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "ZoneSnap")
            image?.isTemplate = true
            button.image = image
            button.toolTip = coordinator.l10n.statusToolTip
        }

        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let l10n = coordinator.l10n
        statusItem.button?.toolTip = l10n.statusToolTip

        if !coordinator.isAccessibilityTrusted {
            let permItem = NSMenuItem(
                title: l10n.menuGrantAccessibility,
                action: #selector(openAccessibilitySettings),
                keyEquivalent: ""
            )
            permItem.target = self
            menu.addItem(permItem)
            menu.addItem(.separator())
        }

        // Core SnapBack actions
        let snapBackItem = NSMenuItem(
            title: l10n.menuSnapBackAll,
            action: #selector(snapBackAll),
            keyEquivalent: ""
        )
        snapBackItem.target = self
        menu.addItem(snapBackItem)

        let restoreOriginalItem = NSMenuItem(
            title: l10n.menuRestoreActiveOriginal,
            action: #selector(restoreActiveWindowOriginal),
            keyEquivalent: ""
        )
        restoreOriginalItem.target = self
        menu.addItem(restoreOriginalItem)

        let saveSnapshotItem = NSMenuItem(
            title: l10n.menuSaveSnapshot,
            action: #selector(saveNamedSnapshot),
            keyEquivalent: ""
        )
        saveSnapshotItem.target = self
        menu.addItem(saveSnapshotItem)

        // Snapshots submenu
        let topoKey = coordinator.displayManager.topologyKey
        let snapshots = coordinator.store.state.snapshots.filter { $0.topologyKey == topoKey }
        if !snapshots.isEmpty {
            let snapMenu = NSMenu()
            for snapshot in snapshots {
                let item = NSMenuItem(
                    title: l10n.menuSnapshotEntry(name: snapshot.name, count: snapshot.bindings.count),
                    action: #selector(applySnapshotItem(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = snapshot.id
                snapMenu.addItem(item)
            }
            let parent = NSMenuItem(title: l10n.menuRestoreSnapshot, action: nil, keyEquivalent: "")
            parent.submenu = snapMenu
            menu.addItem(parent)
        }

        menu.addItem(.separator())

        // Visual Zone Editor
        let editorItem = NSMenuItem(
            title: l10n.menuOpenEditor,
            action: #selector(openEditor),
            keyEquivalent: ""
        )
        editorItem.target = self
        menu.addItem(editorItem)

        // Per-display quick layout switchers
        let displays = coordinator.displayManager.displays
        for display in displays {
            let active = coordinator.activeLayout(for: display)
            let displaySubmenu = NSMenu()
            for layout in coordinator.store.state.layouts {
                let item = NSMenuItem(
                    title: l10n.layoutDisplayName(layout),
                    action: #selector(selectLayoutForDisplay(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.state = (layout.id == active.id) ? .on : .off
                item.representedObject = DisplayLayoutSelection(displayUUID: display.uuid, layoutID: layout.id)
                displaySubmenu.addItem(item)
            }
            displaySubmenu.addItem(.separator())
            let editThis = NSMenuItem(
                title: l10n.menuCustomizeDisplay(display.name),
                action: #selector(openEditorForDisplay(_:)),
                keyEquivalent: ""
            )
            editThis.target = self
            editThis.representedObject = display.uuid
            displaySubmenu.addItem(editThis)

            let title = l10n.menuDisplayLayoutTitle(
                displayName: display.name,
                activeLayoutName: l10n.layoutDisplayName(active),
                isMultiDisplay: displays.count > 1
            )
            let displayMenuItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            displayMenuItem.submenu = displaySubmenu
            menu.addItem(displayMenuItem)
        }

        menu.addItem(.separator())

        let memoryCount = coordinator.store.bindings(forTopologyKey: topoKey).count
        let memoryItem = NSMenuItem(
            title: l10n.menuMemoryAndSnapshots(count: memoryCount),
            action: #selector(openMemoryInspector),
            keyEquivalent: ""
        )
        memoryItem.target = self
        menu.addItem(memoryItem)

        let settingsItem = NSMenuItem(
            title: l10n.menuSettings,
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: l10n.menuQuit,
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions

    @objc private func openAccessibilitySettings() {
        coordinator.accessibility.requestPermissionPrompt()
        coordinator.accessibility.openAccessibilitySettings()
    }

    @objc private func snapBackAll() {
        coordinator.snapBackAll(showToastIfEmpty: true)
    }

    @objc private func restoreActiveWindowOriginal() {
        coordinator.restoreFocusedWindowOriginalFrame()
    }

    @objc private func saveNamedSnapshot() {
        let l10n = coordinator.l10n
        let alert = NSAlert()
        alert.messageText = l10n.alertSaveSnapshotTitle
        alert.informativeText = l10n.alertSaveSnapshotMessage
        alert.addButton(withTitle: l10n.commonSave)
        alert.addButton(withTitle: l10n.commonCancel)

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        input.placeholderString = l10n.alertSaveSnapshotPlaceholder
        alert.accessoryView = input

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            let trimmed = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let fallback = l10n.pick("快照 \(coordinator.store.state.snapshots.count + 1)", "Snapshot \(coordinator.store.state.snapshots.count + 1)")
            let name = trimmed.isEmpty ? fallback : trimmed
            coordinator.saveSnapshot(named: name)
        }
    }

    @objc private func applySnapshotItem(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let snapshot = coordinator.store.state.snapshots.first(where: { $0.id == id }) else {
            return
        }
        coordinator.applySnapshot(snapshot)
    }

    @objc private func openEditor() {
        editorController.open()
    }

    @objc private func openEditorForDisplay(_ sender: NSMenuItem) {
        if let uuid = sender.representedObject as? String,
           let display = coordinator.displayManager.displays.first(where: { $0.uuid == uuid }) {
            editorController.open(for: display)
        } else {
            editorController.open()
        }
    }

    @objc private func selectLayoutForDisplay(_ sender: NSMenuItem) {
        guard let selection = sender.representedObject as? DisplayLayoutSelection,
              let display = coordinator.displayManager.displays.first(where: { $0.uuid == selection.displayUUID }) else {
            return
        }
        coordinator.setActiveLayout(selection.layoutID, for: display)
    }

    @objc private func openMemoryInspector() {
        memoryController.open()
    }

    @objc private func openSettings() {
        settingsController.open()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

private final class DisplayLayoutSelection: NSObject {
    let displayUUID: String
    let layoutID: UUID

    init(displayUUID: String, layoutID: UUID) {
        self.displayUUID = displayUUID
        self.layoutID = layoutID
    }
}
