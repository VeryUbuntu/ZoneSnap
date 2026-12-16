import CoreGraphics
import Foundation
import Testing
@testable import ZoneSnapCore

@Suite("ZoneSnapCore Tests")
struct ZoneSnapCoreTests {
    // MARK: - Coordinate Conversion Tests

    @Test("Primary display AppKit <-> AX coordinate round-trip")
    func coordinateConverterPrimaryDisplay() {
        // Primary display 1920x1080, menu bar 25px at top, dock 70px at bottom
        let primaryHeight: CGFloat = 1080
        let visibleAppKit = CGRect(x: 0, y: 70, width: 1920, height: 985)
        let visibleAX = CoordinateConverter.appKitToAX(visibleAppKit, primaryScreenHeight: primaryHeight)

        #expect(abs(visibleAX.origin.x - 0) < 0.001)
        #expect(abs(visibleAX.origin.y - 25) < 0.001)
        #expect(abs(visibleAX.size.width - 1920) < 0.001)
        #expect(abs(visibleAX.size.height - 985) < 0.001)

        let roundTrip = CoordinateConverter.axToAppKit(visibleAX, primaryScreenHeight: primaryHeight)
        #expect(roundTrip == visibleAppKit)
    }

    @Test("Secondary display positioned above-right converts accurately")
    func coordinateConverterSecondaryDisplayAboveAndRight() {
        // Primary 1440x900; secondary 2560x1440 positioned above-right at x=1440, y=300 in AppKit
        let primaryHeight: CGFloat = 900
        let secondaryAppKit = CGRect(x: 1440, y: 300, width: 2560, height: 1440)
        let secondaryAX = CoordinateConverter.appKitToAX(secondaryAppKit, primaryScreenHeight: primaryHeight)

        // In AX coordinates: y = 900 - 300 - 1440 = -840
        #expect(abs(secondaryAX.origin.x - 1440) < 0.001)
        #expect(abs(secondaryAX.origin.y - (-840)) < 0.001)
        #expect(abs(secondaryAX.width - 2560) < 0.001)
        #expect(abs(secondaryAX.height - 1440) < 0.001)

        let back = CoordinateConverter.axToAppKit(secondaryAX, primaryScreenHeight: primaryHeight)
        #expect(back == secondaryAppKit)
    }

    // MARK: - Zone & Layout Tests

    @Test("NormalizedRect applies outer padding and interior gap evenly")
    func normalizedRectToScreenRectAppliesGapAndPadding() {
        let usable = CGRect(x: 0, y: 25, width: 1000, height: 800)
        let leftHalf = NormalizedRect(x: 0, y: 0, width: 0.5, height: 1.0)
        let rightHalf = NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1.0)

        let leftRect = leftHalf.toScreenRect(in: usable, gap: 10, outerPadding: 10)
        let rightRect = rightHalf.toScreenRect(in: usable, gap: 10, outerPadding: 10)

        #expect(leftRect == CGRect(x: 10, y: 35, width: 485, height: 780))
        #expect(rightRect == CGRect(x: 505, y: 35, width: 485, height: 780))
        #expect(abs((rightRect.minX - leftRect.maxX) - 10) < 0.001)
    }

    @Test("Layout hitTest supports single zone and shared-border multi-zone merge")
    func layoutHitTestSingleAndEdgeMerge() {
        let layout = LayoutPresets.ultrawideFocus() // 0..0.25, 0.25..0.75, 0.75..1.0

        let centerHit = layout.hitTest(normalizedPoint: CGPoint(x: 0.5, y: 0.5), allowEdgeMerge: true)
        #expect(centerHit.map(\.index) == [2])

        let edgeHit = layout.hitTest(normalizedPoint: CGPoint(x: 0.25, y: 0.5), allowEdgeMerge: true)
        #expect(edgeHit.map(\.index) == [1, 2])

        let singleHit = layout.hitTest(normalizedPoint: CGPoint(x: 0.25, y: 0.5), allowEdgeMerge: false)
        #expect(singleHit.count == 1)
    }

    // MARK: - GridSplitter Tests

    @Test("GridSplitter splits horizontally and resizes shared vertical dividers in sync")
    func gridSplitterSplitAndSharedDividerMove() {
        var layout = LayoutPresets.twoColumns()
        #expect(layout.zones.count == 2)

        let rightID = layout.zones[1].id
        layout = GridSplitter.splitHorizontally(layout: layout, zoneID: rightID, ratio: 0.5)
        #expect(layout.zones.count == 3)

        layout = GridSplitter.moveSharedVerticalEdge(layout: layout, from: 0.5, to: 0.65)
        let leftZones = layout.zones.filter { $0.rect.minX == 0 }
        let rightZones = layout.zones.filter { $0.rect.minX > 0 }
        #expect(leftZones.count == 1)
        #expect(rightZones.count == 2)
        #expect(abs(leftZones[0].rect.width - 0.65) < 0.001)
        for rz in rightZones {
            #expect(abs(rz.rect.minX - 0.65) < 0.001)
            #expect(abs(rz.rect.width - 0.35) < 0.001)
        }
    }

    // MARK: - SnapBack WindowMatcher Tests

    @Test("SnapBack matching preserves closed-app empty slots and distinguishes multi-window apps")
    func snapBackMatchingPreservesEmptySlotsAndDistinguishesMultiWindows() {
        let layout = LayoutPresets.ultrawideFocus()
        let zone1 = layout.zones[0]
        let zone2 = layout.zones[1]
        let zone3 = layout.zones[2]

        let bindings = [
            WindowZoneBinding(
                bundleIdentifier: "com.tinyspeck.slackmacgap",
                appName: "Slack",
                titlePattern: "Slack - Engineering",
                windowIndex: 0,
                displayUUID: "DISP-1",
                layoutID: layout.id,
                zoneIDs: [zone1.id],
                fallbackNormalizedRect: zone1.rect
            ),
            WindowZoneBinding(
                bundleIdentifier: "com.microsoft.VSCode",
                appName: "Code",
                titlePattern: "ZoneSnap — main.swift",
                windowIndex: 0,
                displayUUID: "DISP-1",
                layoutID: layout.id,
                zoneIDs: [zone2.id],
                fallbackNormalizedRect: zone2.rect
            ),
            WindowZoneBinding(
                bundleIdentifier: "com.microsoft.VSCode",
                appName: "Code",
                titlePattern: "BackendAPI — server.go",
                windowIndex: 1,
                displayUUID: "DISP-1",
                layoutID: layout.id,
                zoneIDs: [zone3.id],
                fallbackNormalizedRect: zone3.rect
            )
        ]

        let liveWindows = [
            LiveWindowInfo(
                pid: 101,
                bundleIdentifier: "com.microsoft.VSCode",
                appName: "Code",
                title: "BackendAPI — routes.go",
                windowIndex: 0,
                frameAX: CGRect(x: 100, y: 100, width: 800, height: 600)
            ),
            LiveWindowInfo(
                pid: 101,
                bundleIdentifier: "com.microsoft.VSCode",
                appName: "Code",
                title: "ZoneSnap — Zone.swift",
                windowIndex: 1,
                frameAX: CGRect(x: 200, y: 200, width: 800, height: 600)
            ),
            LiveWindowInfo(
                pid: 202,
                bundleIdentifier: "com.spotify.client",
                appName: "Spotify",
                title: "Spotify",
                windowIndex: 0,
                frameAX: CGRect(x: 300, y: 300, width: 900, height: 600)
            )
        ]

        let matches = WindowMatcher.match(windows: liveWindows, bindings: bindings)
        #expect(matches.count == 2)

        let backendMatch = matches.first { $0.window.title.contains("BackendAPI") }
        let zoneSnapMatch = matches.first { $0.window.title.contains("ZoneSnap") }

        #expect(backendMatch?.binding.zoneIDs == [zone3.id])
        #expect(zoneSnapMatch?.binding.zoneIDs == [zone2.id])
        #expect(matches.first { $0.window.bundleIdentifier == "com.spotify.client" } == nil)
    }

    // MARK: - MemoryStore Persistence Tests

    @Test("MemoryStore persists layouts, profiles and bindings to JSON and reloads accurately")
    func memoryStorePersistenceRoundTrip() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZoneSnapTests-\(UUID().uuidString)", isDirectory: true)
        let stateURL = tempDir.appendingPathComponent("state.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let display = DisplayDescriptor(
            displayID: 1,
            uuid: "DISP-MAIN",
            name: "Built-in Retina Display",
            frameAppKit: CGRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrameAppKit: CGRect(x: 0, y: 60, width: 1728, height: 1020),
            primaryScreenHeight: 1117,
            isPrimary: true
        )
        let displays = [display]
        let topoKey = CoordinateConverter.topologyKey(for: displays)

        let store = MemoryStore(storageURL: stateURL)
        let layout = LayoutPresets.primaryStacked()
        store.setActiveLayout(layout.id, for: display, in: displays)

        let safari = LiveWindowInfo(
            pid: 55,
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari",
            title: "GitHub",
            windowIndex: 0,
            frameAX: CGRect(x: 0, y: 37, width: 1000, height: 900)
        )
        store.remember(
            window: safari,
            displayUUID: display.uuid,
            layout: layout,
            zones: [layout.zones[0]],
            topologyKey: topoKey
        )

        let reloaded = MemoryStore(storageURL: stateURL)
        #expect(reloaded.activeLayout(for: display, in: displays).id == layout.id)
        let savedBindings = reloaded.bindings(forTopologyKey: topoKey)
        #expect(savedBindings.count == 1)
        #expect(savedBindings.first?.bundleIdentifier == "com.apple.Safari")
        #expect(savedBindings.first?.zoneIDs == [layout.zones[0].id])
        #expect(
            reloaded.reservedAppNames(forZoneID: layout.zones[0].id, displayUUID: display.uuid, topologyKey: topoKey) == ["Safari"]
        )
    }

    @Test("AppSettings decodes legacy JSON missing newer fields using safe defaults")
    func appSettingsBackwardCompatibleDecoding() throws {
        let legacyJSON = """
        {
            "triggerModifier": "shift",
            "multiZoneModifier": "option",
            "enableEdgeMultiZoneMerge": true,
            "autoRememberOnSnap": true,
            "autoRestoreOnLaunch": true,
            "autoRestoreOnDisplayChange": true,
            "autoSnapNewlyLaunchedApps": true,
            "showReservedBadgesInOverlay": true,
            "launchAtLogin": false,
            "excludedBundleIDs": ["com.apple.Spotlight"]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        #expect(decoded.language == .system)
        #expect(decoded.unsnapBehavior == .restoreSizeOnly)
        #expect(decoded.triggerModifier == .shift)
    }
}
