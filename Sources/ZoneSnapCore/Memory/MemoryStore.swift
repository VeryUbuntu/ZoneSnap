import Foundation

/// Root persisted state stored as JSON on disk.
public struct ZoneSnapState: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var layouts: [ZoneLayout]
    /// Keyed by `topologyKey`.
    public var profiles: [String: DisplayProfile]
    /// Auto-remembered window bindings keyed by `topologyKey`.
    public var autoBindingsByTopology: [String: [WindowZoneBinding]]
    /// User-created named workspace snapshots.
    public var snapshots: [LayoutSnapshot]
    public var settings: AppSettings

    public init(
        schemaVersion: Int = 1,
        layouts: [ZoneLayout] = LayoutPresets.allBuiltIns(),
        profiles: [String: DisplayProfile] = [:],
        autoBindingsByTopology: [String: [WindowZoneBinding]] = [:],
        snapshots: [LayoutSnapshot] = [],
        settings: AppSettings = AppSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.layouts = layouts
        self.profiles = profiles
        self.autoBindingsByTopology = autoBindingsByTopology
        self.snapshots = snapshots
        self.settings = settings
    }
}

/// Manages ZoneSnap state, automatic window-to-zone memory, named snapshots, and JSON persistence.
public final class MemoryStore {
    public private(set) var state: ZoneSnapState
    private let storageURL: URL
    private let fileManager: FileManager

    public init(storageURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.storageURL = appSupport
                .appendingPathComponent("ZoneSnap", isDirectory: true)
                .appendingPathComponent("state.json")
        }
        self.state = ZoneSnapState()
        load()
    }

    public var stateFileURL: URL { storageURL }

    // MARK: - Persistence

    public func load() {
        guard fileManager.fileExists(atPath: storageURL.path) else {
            state = ZoneSnapState()
            ensureBuiltInLayoutsPresent()
            return
        }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            state = try decoder.decode(ZoneSnapState.self, from: data)
            ensureBuiltInLayoutsPresent()
        } catch {
            // Preserve corrupted file as backup rather than silently losing user configs
            let backupURL = storageURL.deletingLastPathComponent()
                .appendingPathComponent("state-corrupted-\(Int(Date().timeIntervalSince1970)).json")
            try? fileManager.copyItem(at: storageURL, to: backupURL)
            state = ZoneSnapState()
            ensureBuiltInLayoutsPresent()
        }
    }

    public func save() {
        do {
            let directory = storageURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: directory.path) {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(state)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            fputs("[ZoneSnap] Failed to save state: \(error)\n", stderr)
        }
    }

    private func ensureBuiltInLayoutsPresent() {
        let existingIDs = Set(state.layouts.map(\.id))
        for preset in LayoutPresets.allBuiltIns() where !existingIDs.contains(preset.id) {
            state.layouts.append(preset)
        }
    }

    // MARK: - Layouts & Profiles

    public func layout(byID id: UUID) -> ZoneLayout? {
        state.layouts.first { $0.id == id }
    }

    public func activeLayout(for display: DisplayDescriptor, in displays: [DisplayDescriptor]) -> ZoneLayout {
        let topologyKey = CoordinateConverter.topologyKey(for: displays)
        if let profile = state.profiles[topologyKey],
           let layoutID = profile.displayLayoutIDs[display.uuid],
           let found = layout(byID: layoutID) {
            return found
        }

        let aspect = display.frameAX.height > 0 ? Double(display.frameAX.width / display.frameAX.height) : 1.6
        let recommendedID = LayoutPresets.recommendedDefaultLayoutID(aspectRatio: aspect)
        return layout(byID: recommendedID) ?? LayoutPresets.twoColumns()
    }

    public func setActiveLayout(
        _ layoutID: UUID,
        for display: DisplayDescriptor,
        in displays: [DisplayDescriptor]
    ) {
        let topologyKey = CoordinateConverter.topologyKey(for: displays)
        var profile = state.profiles[topologyKey] ?? DisplayProfile(
            topologyKey: topologyKey,
            name: displays.map(\.name).joined(separator: " + ")
        )
        profile.displayLayoutIDs[display.uuid] = layoutID
        state.profiles[topologyKey] = profile
        save()
    }

    public func upsertLayout(_ layout: ZoneLayout) {
        if let idx = state.layouts.firstIndex(where: { $0.id == layout.id }) {
            state.layouts[idx] = layout
        } else {
            state.layouts.append(layout)
        }
        save()
    }

    public func deleteCustomLayout(id: UUID) {
        guard let target = state.layouts.first(where: { $0.id == id }), !target.isBuiltIn else { return }
        state.layouts.removeAll { $0.id == id }
        save()
    }

    // MARK: - Auto Memory (SnapBack)

    public func bindings(forTopologyKey topologyKey: String) -> [WindowZoneBinding] {
        state.autoBindingsByTopology[topologyKey] ?? []
    }

    /// Remembers (or updates) a window's assigned Zone(s) for the current display topology.
    @discardableResult
    public func remember(
        window: LiveWindowInfo,
        displayUUID: String,
        layout: ZoneLayout,
        zones: [Zone],
        topologyKey: String
    ) -> WindowZoneBinding? {
        guard let merged = Zone.mergedRect(for: zones) else { return nil }
        var list = state.autoBindingsByTopology[topologyKey] ?? []

        let newBinding = WindowZoneBinding(
            id: UUID(),
            bundleIdentifier: window.bundleIdentifier,
            appName: window.appName,
            titlePattern: window.title,
            windowIndex: window.windowIndex,
            displayUUID: displayUUID,
            layoutID: layout.id,
            zoneIDs: zones.map(\.id),
            fallbackNormalizedRect: merged,
            updatedAt: Date()
        )

        if let existingIdx = WindowMatcher.findExistingBindingIndex(for: window, in: list) {
            var updated = newBinding
            updated.id = list[existingIdx].id
            list[existingIdx] = updated
        } else {
            list.append(newBinding)
        }

        state.autoBindingsByTopology[topologyKey] = list
        save()
        return newBinding
    }

    public func removeBinding(id: UUID, topologyKey: String) {
        state.autoBindingsByTopology[topologyKey]?.removeAll { $0.id == id }
        save()
    }

    public func clearBindings(forTopologyKey topologyKey: String) {
        state.autoBindingsByTopology[topologyKey] = []
        save()
    }

    /// Returns human-readable app names reserved for a specific Zone on a display.
    public func reservedAppNames(
        forZoneID zoneID: UUID,
        displayUUID: String,
        topologyKey: String
    ) -> [String] {
        let bindings = state.autoBindingsByTopology[topologyKey] ?? []
        return bindings
            .filter { $0.displayUUID == displayUUID && $0.zoneIDs.contains(zoneID) }
            .map(\.appName)
    }

    // MARK: - Explicit Snapshots

    @discardableResult
    public func saveSnapshot(
        name: String,
        displays: [DisplayDescriptor],
        liveWindows: [LiveWindowInfo]
    ) -> LayoutSnapshot {
        let topologyKey = CoordinateConverter.topologyKey(for: displays)
        var layoutMap: [String: UUID] = [:]
        for display in displays {
            layoutMap[display.uuid] = activeLayout(for: display, in: displays).id
        }

        // Convert every open window into a binding mapped to its nearest/containing zone
        // while preserving any existing reserved bindings for closed apps.
        var snapshotBindings = state.autoBindingsByTopology[topologyKey] ?? []

        for window in liveWindows {
            let center = CGPoint(x: window.frameAX.midX, y: window.frameAX.midY)
            guard let display = displays.first(where: { $0.contains(axPoint: center) }) ?? displays.first else {
                continue
            }
            let layout = activeLayout(for: display, in: displays)
            let normOriginX = (window.frameAX.origin.x - display.visibleFrameAX.origin.x) / max(1, display.visibleFrameAX.width)
            let normOriginY = (window.frameAX.origin.y - display.visibleFrameAX.origin.y) / max(1, display.visibleFrameAX.height)
            let normW = window.frameAX.width / max(1, display.visibleFrameAX.width)
            let normH = window.frameAX.height / max(1, display.visibleFrameAX.height)
            let fallbackRect = NormalizedRect(
                x: Double(normOriginX),
                y: Double(normOriginY),
                width: Double(normW),
                height: Double(normH)
            ).clamped()

            // Find zones significantly covered by this window (>= 45% of the zone's area)
            let coveredZones = layout.zones.filter { zone in
                let interX1 = max(zone.rect.minX, fallbackRect.minX)
                let interY1 = max(zone.rect.minY, fallbackRect.minY)
                let interX2 = min(zone.rect.maxX, fallbackRect.maxX)
                let interY2 = min(zone.rect.maxY, fallbackRect.maxY)
                let interArea = max(0, interX2 - interX1) * max(0, interY2 - interY1)
                return zone.rect.area > 0 && (interArea / zone.rect.area) >= 0.45
            }

            let zoneIDs: [UUID]
            if !coveredZones.isEmpty {
                zoneIDs = coveredZones.map(\.id)
            } else {
                let normCenter = display.normalizedPoint(fromAXPoint: center)
                zoneIDs = layout.hitTest(normalizedPoint: normCenter, allowEdgeMerge: false).map(\.id)
            }

            let binding = WindowZoneBinding(
                bundleIdentifier: window.bundleIdentifier,
                appName: window.appName,
                titlePattern: window.title,
                windowIndex: window.windowIndex,
                displayUUID: display.uuid,
                layoutID: layout.id,
                zoneIDs: zoneIDs,
                fallbackNormalizedRect: fallbackRect,
                updatedAt: Date()
            )

            if let idx = WindowMatcher.findExistingBindingIndex(for: window, in: snapshotBindings) {
                var updated = binding
                updated.id = snapshotBindings[idx].id
                snapshotBindings[idx] = updated
            } else {
                snapshotBindings.append(binding)
            }
        }

        let snapshot = LayoutSnapshot(
            name: name,
            topologyKey: topologyKey,
            displayLayoutIDs: layoutMap,
            bindings: snapshotBindings
        )

        if let existingIdx = state.snapshots.firstIndex(where: { $0.name == name && $0.topologyKey == topologyKey }) {
            state.snapshots[existingIdx] = snapshot
        } else {
            state.snapshots.append(snapshot)
        }
        // Also sync auto bindings so SnapBack immediately reflects the freshly saved snapshot
        state.autoBindingsByTopology[topologyKey] = snapshotBindings
        save()
        return snapshot
    }

    public func applySnapshotAsActiveMemory(_ snapshot: LayoutSnapshot) {
        var profile = state.profiles[snapshot.topologyKey] ?? DisplayProfile(
            topologyKey: snapshot.topologyKey,
            name: snapshot.name
        )
        profile.displayLayoutIDs = snapshot.displayLayoutIDs
        state.profiles[snapshot.topologyKey] = profile
        state.autoBindingsByTopology[snapshot.topologyKey] = snapshot.bindings
        save()
    }

    public func deleteSnapshot(id: UUID) {
        state.snapshots.removeAll { $0.id == id }
        save()
    }

    // MARK: - Settings

    public func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        mutate(&state.settings)
        save()
    }
}
