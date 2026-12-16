import AppKit
import Combine
import Foundation
import ZoneSnapCore

/// Runtime key identifying a live macOS window instance during the current session.
private struct WindowRuntimeKey: Hashable {
    let pid: Int32
    let elementHash: CFHashCode
}

/// Remembers a window's pre-snap frame so dragging it out of a zone (or pressing ⌃⌥Z)
/// can restore its original size (and optionally original position).
private struct SnappedWindowRecord {
    var originalFrame: CGRect
    var snappedFrame: CGRect
    var isCurrentlySnapped: Bool
}

/// Central runtime engine coordinating display topology, FancyZones drag snapping,
/// multi-zone merging, unsnap restore, SnapBack memory & reserved slots, hotkeys, and auto-restore.
@MainActor
final class ZoneSnapCoordinator: ObservableObject {
    @Published private(set) var isAccessibilityTrusted: Bool = false
    @Published private(set) var stateVersion: Int = 0

    let store: MemoryStore
    let displayManager: DisplayManager
    let accessibility: AccessibilityService
    let overlayController: ZoneOverlayController
    let toastHUD: ToastHUDController

    private let dragMonitor: DragMonitor
    private let hotkeyManager: HotkeyManager
    private let appLaunchObserver: AppLaunchObserver
    private var trustPollTimer: Timer?

    // Active drag selection state
    private var activeDragDisplayUUID: String?
    private var accumulatedMultiZoneIDs: Set<UUID> = []
    private var currentHoveredZones: [Zone] = []

    // Pre-snap window geometry cache for unsnap & ⌃⌥Z restore
    private var snappedRecords: [WindowRuntimeKey: SnappedWindowRecord] = [:]

    // UI window openers injected by AppDelegate
    var onRequestOpenEditor: (() -> Void)?
    var onStateChanged: (() -> Void)?

    init(
        store: MemoryStore = MemoryStore(),
        displayManager: DisplayManager? = nil,
        accessibility: AccessibilityService = AccessibilityService()
    ) {
        self.store = store
        self.displayManager = displayManager ?? DisplayManager()
        self.accessibility = accessibility
        self.overlayController = ZoneOverlayController()
        self.toastHUD = ToastHUDController()
        self.hotkeyManager = HotkeyManager()
        self.appLaunchObserver = AppLaunchObserver()
        self.dragMonitor = DragMonitor(
            accessibility: accessibility,
            excludedBundleIDsProvider: { Set(store.state.settings.excludedBundleIDs) }
        )

        wireCallbacks()
    }

    var l10n: L10n {
        L10n(store.state.settings.language)
    }

    func start() {
        refreshTrustStatus()
        hotkeyManager.registerDefaults()

        if isAccessibilityTrusted {
            dragMonitor.start()
            if store.state.settings.autoRestoreOnLaunch {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    guard let self else { return }
                    self.snapBackAll(showToastIfEmpty: false, reason: self.l10n.toastStartupRestore)
                }
            }
        } else {
            accessibility.requestPermissionPrompt()
            startTrustPolling()
        }
    }

    func stop() {
        trustPollTimer?.invalidate()
        dragMonitor.stop()
        hotkeyManager.unregisterAll()
        overlayController.hide()
    }

    func refreshTrustStatus() {
        let trusted = accessibility.isTrusted()
        let becameTrusted = !isAccessibilityTrusted && trusted
        isAccessibilityTrusted = trusted
        if trusted && !dragMonitor.isRunning {
            dragMonitor.start()
        }
        if becameTrusted {
            trustPollTimer?.invalidate()
            trustPollTimer = nil
            notifyStateChanged()
            toastHUD.show(icon: "checkmark.shield.fill", title: l10n.toastAccessibilityTitle, subtitle: l10n.toastAccessibilitySubtitle)
        }
    }

    func notifyStateChanged() {
        stateVersion += 1
        onStateChanged?()
    }

    // MARK: - SnapBack Restore & Snapshots

    /// Restores all currently open remembered windows to their bound Zones.
    /// Closed apps keep their Zones reserved (empty) without being overwritten.
    @discardableResult
    func snapBackAll(showToastIfEmpty: Bool = true, reason: String? = nil) -> (restored: Int, reservedEmpty: Int) {
        guard accessibility.isTrusted() else {
            accessibility.requestPermissionPrompt()
            return (0, 0)
        }

        let displays = displayManager.displays
        let topoKey = displayManager.topologyKey
        let bindings = store.bindings(forTopologyKey: topoKey)

        guard !bindings.isEmpty else {
            if showToastIfEmpty {
                toastHUD.show(
                    icon: "tray",
                    title: l10n.toastNoMemoryTitle,
                    subtitle: l10n.toastNoMemorySubtitle(trigger: store.state.settings.triggerModifier)
                )
            }
            return (0, 0)
        }

        let excluded = Set(store.state.settings.excludedBundleIDs)
        let handles = accessibility.listStandardWindows(excluding: excluded)
        let handleByInfo = Dictionary(handles.map { ($0.info, $0) }, uniquingKeysWith: { first, _ in first })
        let matches = WindowMatcher.match(windows: handles.map(\.info), bindings: bindings)

        var restoredCount = 0
        for match in matches {
            guard let handle = handleByInfo[match.window] else { continue }
            guard let targetRect = resolveTargetFrame(for: match.binding, displays: displays) else { continue }
            snapWindow(handle: handle, to: targetRect, preSnapFrame: handle.info.frameAX)
            restoredCount += 1
        }

        let reservedEmpty = max(0, bindings.count - restoredCount)
        if restoredCount > 0 || showToastIfEmpty {
            toastHUD.show(
                icon: "arrow.uturn.backward.circle.fill",
                title: reason ?? l10n.toastSnapBackDefault,
                subtitle: l10n.toastRestoreSubtitle(restored: restoredCount, reservedEmpty: reservedEmpty)
            )
        }

        return (restoredCount, reservedEmpty)
    }

    /// Saves a named snapshot of the current display layouts and all open windows
    /// (while keeping existing reserved slots for closed apps intact).
    @discardableResult
    func saveSnapshot(named name: String) -> LayoutSnapshot {
        let excluded = Set(store.state.settings.excludedBundleIDs)
        let windows = accessibility.listStandardWindows(excluding: excluded).map(\.info)
        let snapshot = store.saveSnapshot(
            name: name,
            displays: displayManager.displays,
            liveWindows: windows
        )
        notifyStateChanged()
        toastHUD.show(
            icon: "camera.aperture",
            title: l10n.toastSnapshotSavedTitle,
            subtitle: l10n.toastSnapshotSavedSubtitle(name: snapshot.name, count: snapshot.bindings.count)
        )
        return snapshot
    }

    func applySnapshot(_ snapshot: LayoutSnapshot) {
        store.applySnapshotAsActiveMemory(snapshot)
        notifyStateChanged()
        snapBackAll(showToastIfEmpty: true, reason: l10n.toastRestoredSnapshotTitle(snapshot.name))
    }

    /// Moves the currently focused window to the next or previous zone in its display layout and remembers it.
    func cycleFocusedWindow(direction: Int) {
        guard accessibility.isTrusted() else {
            accessibility.requestPermissionPrompt()
            return
        }
        let excluded = Set(store.state.settings.excludedBundleIDs)
        guard let focused = accessibility.focusedStandardWindow(excluding: excluded) else { return }

        let center = CGPoint(x: focused.info.frameAX.midX, y: focused.info.frameAX.midY)
        guard let display = displayManager.display(containingAXPoint: center) ?? displayManager.displays.first else {
            return
        }
        let layout = store.activeLayout(for: display, in: displayManager.displays)
        let sortedZones = layout.zones.sorted { $0.index < $1.index }
        guard !sortedZones.isEmpty else { return }

        let normCenter = display.normalizedPoint(fromAXPoint: center)
        let currentZones = layout.hitTest(normalizedPoint: normCenter, allowEdgeMerge: false)
        let currentIdx = currentZones.first.flatMap { z in sortedZones.firstIndex(where: { $0.id == z.id }) } ?? 0

        let nextIdx = (currentIdx + direction + sortedZones.count) % sortedZones.count
        let targetZone = sortedZones[nextIdx]
        let frame = targetZone.rect.toScreenRect(
            in: display.visibleFrameAX,
            gap: layout.gap,
            outerPadding: layout.outerPadding
        )
        snapWindow(handle: focused, to: frame, preSnapFrame: focused.info.frameAX)

        if store.state.settings.autoRememberOnSnap {
            store.remember(
                window: focused.info,
                displayUUID: display.uuid,
                layout: layout,
                zones: [targetZone],
                topologyKey: displayManager.topologyKey
            )
            notifyStateChanged()
        }
    }

    /// Restores the currently focused window back to its pre-snap original size and position (⌃⌥Z).
    func restoreFocusedWindowOriginalFrame() {
        guard accessibility.isTrusted() else {
            accessibility.requestPermissionPrompt()
            return
        }
        let excluded = Set(store.state.settings.excludedBundleIDs)
        guard let focused = accessibility.focusedStandardWindow(excluding: excluded) else { return }
        let key = runtimeKey(for: focused)
        guard var record = snappedRecords[key] else {
            toastHUD.show(
                icon: "arrow.uturn.left.circle",
                title: l10n.toastNoOriginalSizeTitle,
                subtitle: l10n.toastNoOriginalSizeSubtitle
            )
            return
        }

        accessibility.setFrame(record.originalFrame, for: focused.element)
        record.isCurrentlySnapped = false
        snappedRecords[key] = record
        toastHUD.show(
            icon: "arrow.up.left.and.arrow.down.right",
            title: l10n.toastRestoredOriginalTitle,
            subtitle: l10n.toastRestoredOriginalSubtitle(focused.info.appName),
            duration: 1.6
        )
    }

    func activeLayout(for display: DisplayDescriptor) -> ZoneLayout {
        store.activeLayout(for: display, in: displayManager.displays)
    }

    func setActiveLayout(_ layoutID: UUID, for display: DisplayDescriptor) {
        store.setActiveLayout(layoutID, for: display, in: displayManager.displays)
        notifyStateChanged()
    }

    func liveWindowBundleIDs() -> Set<String> {
        let excluded = Set(store.state.settings.excludedBundleIDs)
        return Set(accessibility.listStandardWindows(excluding: excluded).map(\.info.bundleIdentifier))
    }

    // MARK: - Window Snap & Unsnap Core

    private func runtimeKey(for handle: LiveWindowHandle) -> WindowRuntimeKey {
        WindowRuntimeKey(pid: handle.info.pid, elementHash: CFHash(handle.element))
    }

    private func snapWindow(handle: LiveWindowHandle, to targetFrame: CGRect, preSnapFrame: CGRect) {
        let key = runtimeKey(for: handle)
        if var existing = snappedRecords[key] {
            if !existing.isCurrentlySnapped {
                existing.originalFrame = preSnapFrame
            }
            existing.snappedFrame = targetFrame
            existing.isCurrentlySnapped = true
            snappedRecords[key] = existing
        } else {
            snappedRecords[key] = SnappedWindowRecord(
                originalFrame: preSnapFrame,
                snappedFrame: targetFrame,
                isCurrentlySnapped: true
            )
        }

        accessibility.setFrame(targetFrame, for: handle.element)
    }

    /// Called when a drag ends WITHOUT snapping into a zone (e.g. normal drag out of a zone,
    /// or user released Shift to cancel snapping). If the window was previously snapped,
    /// restores its original size (or size + position) according to settings.
    private func handleUnsnapIfNeeded(snapshot: DragMonitor.DragSnapshot) {
        let key = runtimeKey(for: snapshot.window)
        guard var record = snappedRecords[key], record.isCurrentlySnapped else { return }

        guard let currentFrame = accessibility.currentFrame(of: snapshot.window.element) else { return }
        let dragDistance = hypot(
            currentFrame.origin.x - snapshot.initialFrame.origin.x,
            currentFrame.origin.y - snapshot.initialFrame.origin.y
        )
        // Require intentional drag movement away from the zone before unsnapping
        guard dragDistance >= 12 else { return }

        let behavior = store.state.settings.unsnapBehavior
        record.isCurrentlySnapped = false
        snappedRecords[key] = record

        switch behavior {
        case .keepZoneSize:
            return

        case .restoreSizeAndPosition:
            accessibility.setFrame(record.originalFrame, for: snapshot.window.element)
            toastHUD.show(
                icon: "arrow.up.left.and.arrow.down.right",
                title: l10n.toastUnsnapSizePosTitle,
                subtitle: l10n.toastUnsnapSizePosSubtitle(snapshot.window.info.appName),
                duration: 1.6
            )

        case .restoreSizeOnly:
            let origSize = record.originalFrame.size
            // Keep window anchored where the user dropped it, while keeping cursor over the titlebar
            var newX = currentFrame.origin.x
            if snapshot.cursorAX.x < newX + 24 || snapshot.cursorAX.x > newX + origSize.width - 24 {
                newX = snapshot.cursorAX.x - origSize.width * 0.5
            }
            var newY = currentFrame.origin.y

            // Clamp smoothly within the target display's usable bounds so the restored window never goes off-screen
            if let display = displayManager.display(containingAXPoint: snapshot.cursorAX) ?? displayManager.displays.first {
                let bounds = display.visibleFrameAX
                let clampedW = min(origSize.width, bounds.width)
                let clampedH = min(origSize.height, bounds.height)
                newX = min(max(newX, bounds.minX), bounds.maxX - clampedW)
                newY = min(max(newY, bounds.minY), bounds.maxY - clampedH)
                let restoredFrame = CGRect(x: newX.rounded(), y: newY.rounded(), width: clampedW.rounded(), height: clampedH.rounded())
                accessibility.setFrame(restoredFrame, for: snapshot.window.element)
            } else {
                let restoredFrame = CGRect(x: newX.rounded(), y: newY.rounded(), width: origSize.width.rounded(), height: origSize.height.rounded())
                accessibility.setFrame(restoredFrame, for: snapshot.window.element)
            }
        }
    }

    // MARK: - Wiring

    private func wireCallbacks() {
        displayManager.onDisplaysChanged = { [weak self] _, _ in
            guard let self else { return }
            self.notifyStateChanged()
            if self.store.state.settings.autoRestoreOnDisplayChange {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self else { return }
                    self.snapBackAll(showToastIfEmpty: false, reason: self.l10n.toastDisplayRestored)
                }
            }
        }

        dragMonitor.onDragUpdate = { [weak self] snapshot in
            Task { @MainActor [weak self] in
                self?.handleDragUpdate(snapshot)
            }
        }

        dragMonitor.onDragEnd = { [weak self] snapshot in
            Task { @MainActor [weak self] in
                self?.handleDragEnd(snapshot)
            }
        }

        dragMonitor.onDragCancelled = { [weak self] in
            Task { @MainActor [weak self] in
                self?.cancelDragOverlay()
            }
        }

        hotkeyManager.onAction = { [weak self] action in
            Task { @MainActor [weak self] in
                self?.handleHotkey(action)
            }
        }

        appLaunchObserver.onAppLaunched = { [weak self] app in
            self?.handleAppLaunched(app)
        }
    }

    private func handleHotkey(_ action: HotkeyAction) {
        switch action {
        case .snapBackAll:
            snapBackAll(showToastIfEmpty: true)
        case .saveSnapshot:
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            let prefix = l10n.pick("快速快照", "Quick Snapshot")
            saveSnapshot(named: "\(prefix) \(formatter.string(from: Date()))")
        case .openZoneEditor:
            onRequestOpenEditor?()
        case .movePreviousZone:
            cycleFocusedWindow(direction: -1)
        case .moveNextZone:
            cycleFocusedWindow(direction: 1)
        case .restoreOriginalFrame:
            restoreFocusedWindowOriginalFrame()
        }
    }

    // MARK: - Drag Handling (FancyZones)

    private func handleDragUpdate(_ snapshot: DragMonitor.DragSnapshot) {
        let settings = store.state.settings
        guard !snapshot.wasCancelled, snapshot.flags.matches(trigger: settings.triggerModifier) else {
            if overlayController.isVisible {
                cancelDragOverlay()
            }
            return
        }

        let displays = displayManager.displays
        let topoKey = displayManager.topologyKey

        if !overlayController.isVisible {
            accumulatedMultiZoneIDs.removeAll()
            let hint = l10n.overlayDragHint(settings: settings)

            overlayController.show(
                displays: displays,
                displayManager: displayManager,
                layoutProvider: { [weak self] display in
                    self?.store.activeLayout(for: display, in: displays) ?? LayoutPresets.twoColumns()
                },
                reservedAppsProvider: { [weak self] display, layout in
                    guard let self else { return [:] }
                    var map: [UUID: [String]] = [:]
                    for zone in layout.zones {
                        let names = self.store.reservedAppNames(
                            forZoneID: zone.id,
                            displayUUID: display.uuid,
                            topologyKey: topoKey
                        )
                        if !names.isEmpty {
                            map[zone.id] = names
                        }
                    }
                    return map
                },
                showReservedBadges: settings.showReservedBadgesInOverlay,
                multiZoneHint: hint,
                language: settings.language
            )
        }

        guard let display = displayManager.display(containingAXPoint: snapshot.cursorAX) else {
            currentHoveredZones = []
            overlayController.updateHighlight(activeDisplayUUID: nil, highlightedZoneIDs: [], isMultiZoneMode: false)
            return
        }

        if activeDragDisplayUUID != display.uuid {
            activeDragDisplayUUID = display.uuid
            accumulatedMultiZoneIDs.removeAll()
        }

        let layout = store.activeLayout(for: display, in: displays)
        let normPoint = display.normalizedPoint(fromAXPoint: snapshot.cursorAX)
        let isMultiKeyHeld = snapshot.flags.matches(multiZone: settings.multiZoneModifier) &&
            settings.multiZoneModifier.rawValue != settings.triggerModifier.rawValue

        let hitZones = layout.hitTest(
            normalizedPoint: normPoint,
            allowEdgeMerge: settings.enableEdgeMultiZoneMerge
        )

        if isMultiKeyHeld {
            for z in hitZones {
                accumulatedMultiZoneIDs.insert(z.id)
            }
            let selected = layout.zones.filter { accumulatedMultiZoneIDs.contains($0.id) }
            currentHoveredZones = selected.isEmpty ? hitZones : selected
        } else {
            accumulatedMultiZoneIDs = Set(hitZones.map(\.id))
            currentHoveredZones = hitZones
        }

        overlayController.updateHighlight(
            activeDisplayUUID: display.uuid,
            highlightedZoneIDs: Set(currentHoveredZones.map(\.id)),
            isMultiZoneMode: currentHoveredZones.count > 1
        )
    }

    private func handleDragEnd(_ snapshot: DragMonitor.DragSnapshot) {
        let settings = store.state.settings
        // Strictly verify the trigger modifier is STILL held at mouse-up so releasing Shift cancels snapping!
        let triggerStillHeld = snapshot.flags.matches(trigger: settings.triggerModifier)
        let shouldSnap = !snapshot.wasCancelled &&
            triggerStillHeld &&
            overlayController.isVisible &&
            !currentHoveredZones.isEmpty

        let selectedZones = currentHoveredZones
        let targetDisplayUUID = activeDragDisplayUUID

        cancelDragOverlay()

        guard shouldSnap,
              let displayUUID = targetDisplayUUID,
              let display = displayManager.displays.first(where: { $0.uuid == displayUUID }) else {
            // Drag ended without snapping into a zone -> check if user dragged a snapped window out!
            handleUnsnapIfNeeded(snapshot: snapshot)
            return
        }

        let layout = store.activeLayout(for: display, in: displayManager.displays)
        guard let mergedRect = Zone.mergedRect(for: selectedZones) else { return }

        let targetFrame = mergedRect.toScreenRect(
            in: display.visibleFrameAX,
            gap: layout.gap,
            outerPadding: layout.outerPadding
        )
        snapWindow(handle: snapshot.window, to: targetFrame, preSnapFrame: snapshot.initialFrame)

        if settings.autoRememberOnSnap {
            store.remember(
                window: snapshot.window.info,
                displayUUID: display.uuid,
                layout: layout,
                zones: selectedZones,
                topologyKey: displayManager.topologyKey
            )
            notifyStateChanged()
        }
    }

    private func cancelDragOverlay() {
        overlayController.hide()
        activeDragDisplayUUID = nil
        accumulatedMultiZoneIDs.removeAll()
        currentHoveredZones = []
    }

    // MARK: - Newly Launched App Auto-Snap (Reserved Slot Fulfillment)

    private func handleAppLaunched(_ app: NSRunningApplication) {
        guard store.state.settings.autoSnapNewlyLaunchedApps,
              accessibility.isTrusted(),
              app.activationPolicy == .regular,
              let bundleID = app.bundleIdentifier,
              !store.state.settings.excludedBundleIDs.contains(bundleID) else {
            return
        }

        let topoKey = displayManager.topologyKey
        let rememberedForApp = store.bindings(forTopologyKey: topoKey)
            .filter { $0.bundleIdentifier == bundleID }

        // Brand-new app with no memory? Leave it completely untouched so the user can drag & place it!
        guard !rememberedForApp.isEmpty else { return }

        let retryDelays: [TimeInterval] = [0.35, 0.9, 1.8, 3.0]
        probeNewlyLaunchedApp(app: app, bindings: rememberedForApp, delays: retryDelays, attempt: 0)
    }

    private func probeNewlyLaunchedApp(
        app: NSRunningApplication,
        bindings: [WindowZoneBinding],
        delays: [TimeInterval],
        attempt: Int
    ) {
        guard attempt < delays.count, !app.isTerminated else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + delays[attempt]) { [weak self] in
            guard let self, !app.isTerminated else { return }
            let handles = self.accessibility.standardWindows(for: app)
            if handles.isEmpty {
                self.probeNewlyLaunchedApp(app: app, bindings: bindings, delays: delays, attempt: attempt + 1)
                return
            }

            let handleByInfo = Dictionary(handles.map { ($0.info, $0) }, uniquingKeysWith: { first, _ in first })
            let matches = WindowMatcher.match(windows: handles.map(\.info), bindings: bindings)
            var snapped = 0
            for match in matches {
                guard let handle = handleByInfo[match.window],
                      let targetRect = self.resolveTargetFrame(for: match.binding, displays: self.displayManager.displays) else {
                    continue
                }
                self.snapWindow(handle: handle, to: targetRect, preSnapFrame: handle.info.frameAX)
                snapped += 1
            }

            if snapped > 0 {
                let appName = app.localizedName ?? (app.bundleIdentifier ?? "App")
                self.toastHUD.show(
                    icon: "sparkles.rectangle.stack",
                    title: self.l10n.toastAppSnappedBackTitle(appName),
                    subtitle: self.l10n.toastAppSnappedBackSubtitle,
                    duration: 1.6
                )
            }
        }
    }

    // MARK: - Helpers

    private func resolveTargetFrame(
        for binding: WindowZoneBinding,
        displays: [DisplayDescriptor]
    ) -> CGRect? {
        guard let display = displays.first(where: { $0.uuid == binding.displayUUID }) ?? displays.first else {
            return nil
        }

        let activeLayout = store.activeLayout(for: display, in: displays)
        if let frame = activeLayout.targetFrame(forZoneIDs: binding.zoneIDs, in: display.visibleFrameAX) {
            return frame
        }

        if let originalLayout = store.layout(byID: binding.layoutID),
           let frame = originalLayout.targetFrame(forZoneIDs: binding.zoneIDs, in: display.visibleFrameAX) {
            return frame
        }

        return binding.fallbackNormalizedRect.toScreenRect(
            in: display.visibleFrameAX,
            gap: activeLayout.gap,
            outerPadding: activeLayout.outerPadding
        )
    }

    private func startTrustPolling() {
        trustPollTimer?.invalidate()
        trustPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshTrustStatus()
            }
        }
    }
}
