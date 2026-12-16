import AppKit
import SwiftUI
import ZoneSnapCore

/// Preferences window for language, permissions, drag triggers, SnapBack behavior, and shortcuts.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let coordinator: ZoneSnapCoordinator

    init(coordinator: ZoneSnapCoordinator) {
        self.coordinator = coordinator
    }

    func open() {
        if let window {
            window.title = coordinator.l10n.settingsWindowTitle
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = SettingsView(coordinator: coordinator) { [weak self] newTitle in
            self?.window?.title = newTitle
        }
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 610),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        w.title = coordinator.l10n.settingsWindowTitle
        w.center()
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: contentView)
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        self.window = w
    }
}

private struct SettingsView: View {
    @ObservedObject var coordinator: ZoneSnapCoordinator
    let onTitleChanged: (String) -> Void

    var body: some View {
        let _ = coordinator.stateVersion
        let settings = coordinator.store.state.settings
        let l10n = coordinator.l10n

        Form {
            Section(l10n.settingsSectionGeneral) {
                Picker(l10n.settingsLanguageLabel, selection: Binding(
                    get: { settings.language },
                    set: { newLang in
                        coordinator.store.updateSettings { $0.language = newLang }
                        coordinator.notifyStateChanged()
                        onTitleChanged(coordinator.l10n.settingsWindowTitle)
                    }
                )) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(l10n.languageName(option)).tag(option)
                    }
                }

                Toggle(l10n.settingsLaunchAtLogin, isOn: Binding(
                    get: { settings.launchAtLogin || LaunchAtLoginManager.isEnabled },
                    set: { newVal in
                        LaunchAtLoginManager.setEnabled(newVal)
                        coordinator.store.updateSettings { $0.launchAtLogin = newVal }
                        coordinator.notifyStateChanged()
                    }
                ))
            }

            Section(l10n.settingsSectionAccessibility) {
                HStack {
                    Image(systemName: coordinator.isAccessibilityTrusted ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(coordinator.isAccessibilityTrusted ? .green : .orange)
                        .font(.system(size: 18))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(coordinator.isAccessibilityTrusted ? l10n.settingsAccessibilityGranted : l10n.settingsAccessibilityRequired)
                            .font(.system(size: 13, weight: .semibold))
                        Text(l10n.settingsAccessibilityDesc)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !coordinator.isAccessibilityTrusted {
                        Button(l10n.settingsOpenSystemSettings) {
                            coordinator.accessibility.openAccessibilitySettings()
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button(l10n.settingsRecheck) {
                            coordinator.refreshTrustStatus()
                        }
                    }
                }
            }

            Section(l10n.settingsSectionDragging) {
                Picker(l10n.settingsTriggerModifier, selection: binding(\.triggerModifier)) {
                    ForEach(TriggerModifier.allCases) { mod in
                        Text(l10n.triggerModifierName(mod)).tag(mod)
                    }
                }

                Picker(l10n.settingsMultiZoneModifier, selection: binding(\.multiZoneModifier)) {
                    ForEach(MultiZoneModifier.allCases) { mod in
                        Text(l10n.multiZoneModifierName(mod)).tag(mod)
                    }
                }

                Picker(l10n.settingsUnsnapBehavior, selection: binding(\.unsnapBehavior)) {
                    ForEach(UnsnapBehavior.allCases) { mode in
                        Text(l10n.unsnapBehaviorName(mode)).tag(mode)
                    }
                }

                Toggle(l10n.settingsEdgeMerge, isOn: binding(\.enableEdgeMultiZoneMerge))
                Toggle(l10n.settingsShowReservedBadges, isOn: binding(\.showReservedBadgesInOverlay))
            }

            Section(l10n.settingsSectionMemory) {
                Toggle(l10n.settingsAutoRemember, isOn: binding(\.autoRememberOnSnap))
                Toggle(l10n.settingsAutoRestoreLaunch, isOn: binding(\.autoRestoreOnLaunch))
                Toggle(l10n.settingsAutoRestoreDisplay, isOn: binding(\.autoRestoreOnDisplayChange))
                Toggle(l10n.settingsAutoSnapNewApps, isOn: binding(\.autoSnapNewlyLaunchedApps))
            }

            Section(l10n.settingsSectionShortcuts) {
                shortcutRow(l10n.shortcutSnapBackAll, "⌃⌥R")
                shortcutRow(l10n.shortcutRestoreOriginal, "⌃⌥Z")
                shortcutRow(l10n.shortcutSaveSnapshot, "⌃⌥S")
                shortcutRow(l10n.shortcutOpenEditor, "⌃⌥E")
                shortcutRow(l10n.shortcutCycleZone, "⌃⌥← / ⌃⌥→")
            }

            Section(l10n.settingsSectionStorage) {
                HStack {
                    Text(coordinator.store.stateFileURL.path)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button(l10n.settingsRevealInFinder) {
                        NSWorkspace.shared.activateFileViewerSelecting([coordinator.store.stateFileURL])
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 610)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { coordinator.store.state.settings[keyPath: keyPath] },
            set: { newValue in
                coordinator.store.updateSettings { $0[keyPath: keyPath] = newValue }
                coordinator.notifyStateChanged()
            }
        )
    }

    private func shortcutRow(_ label: String, _ shortcut: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(shortcut)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
        }
    }
}
