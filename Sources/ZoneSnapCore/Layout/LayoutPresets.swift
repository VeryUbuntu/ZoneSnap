import Foundation

/// Deterministic built-in FancyZones-style layout presets.
/// Using fixed UUIDs guarantees layout & zone bindings remain stable across restarts.
public enum LayoutPresets {
    public static let twoColumnsID = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    public static let threeColumnsEqualID = UUID(uuidString: "10000000-0000-4000-8000-000000000002")!
    public static let ultrawideFocusID = UUID(uuidString: "10000000-0000-4000-8000-000000000003")!
    public static let primaryStackedID = UUID(uuidString: "10000000-0000-4000-8000-000000000004")!
    public static let quadrantsID = UUID(uuidString: "10000000-0000-4000-8000-000000000005")!
    public static let sixGridID = UUID(uuidString: "10000000-0000-4000-8000-000000000006")!
    public static let leftFocusID = UUID(uuidString: "10000000-0000-4000-8000-000000000007")!

    public static func allBuiltIns() -> [ZoneLayout] {
        [
            twoColumns(),
            ultrawideFocus(),
            primaryStacked(),
            threeColumnsEqual(),
            quadrants(),
            sixGrid(),
            leftFocus()
        ]
    }

    /// Recommends a default layout based on display aspect ratio (ultrawide vs standard).
    public static func recommendedDefaultLayoutID(aspectRatio: Double) -> UUID {
        if aspectRatio >= 2.0 {
            return ultrawideFocusID
        }
        return primaryStackedID
    }

    public static func twoColumns() -> ZoneLayout {
        ZoneLayout(
            id: twoColumnsID,
            name: "2 Columns (50 / 50)",
            zones: [
                Zone(id: zoneUUID(1, 1), index: 1, rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0)),
                Zone(id: zoneUUID(1, 2), index: 2, rect: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0))
            ],
            isBuiltIn: true
        )
    }

    public static func threeColumnsEqual() -> ZoneLayout {
        let w = 1.0 / 3.0
        return ZoneLayout(
            id: threeColumnsEqualID,
            name: "3 Columns (Equal)",
            zones: [
                Zone(id: zoneUUID(2, 1), index: 1, rect: NormalizedRect(x: 0.0, y: 0.0, width: w, height: 1.0)),
                Zone(id: zoneUUID(2, 2), index: 2, rect: NormalizedRect(x: w, y: 0.0, width: w, height: 1.0)),
                Zone(id: zoneUUID(2, 3), index: 3, rect: NormalizedRect(x: 2 * w, y: 0.0, width: 1.0 - 2 * w, height: 1.0))
            ],
            isBuiltIn: true
        )
    }

    public static func ultrawideFocus() -> ZoneLayout {
        ZoneLayout(
            id: ultrawideFocusID,
            name: "Ultrawide Focus (25 / 50 / 25)",
            zones: [
                Zone(id: zoneUUID(3, 1), index: 1, name: "Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.25, height: 1.0)),
                Zone(id: zoneUUID(3, 2), index: 2, name: "Center Focus", rect: NormalizedRect(x: 0.25, y: 0.0, width: 0.50, height: 1.0)),
                Zone(id: zoneUUID(3, 3), index: 3, name: "Right", rect: NormalizedRect(x: 0.75, y: 0.0, width: 0.25, height: 1.0))
            ],
            isBuiltIn: true
        )
    }

    public static func primaryStacked() -> ZoneLayout {
        ZoneLayout(
            id: primaryStackedID,
            name: "Primary + Stacked (60 / 40)",
            zones: [
                Zone(id: zoneUUID(4, 1), index: 1, name: "Primary", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.60, height: 1.0)),
                Zone(id: zoneUUID(4, 2), index: 2, name: "Top Right", rect: NormalizedRect(x: 0.60, y: 0.0, width: 0.40, height: 0.50)),
                Zone(id: zoneUUID(4, 3), index: 3, name: "Bottom Right", rect: NormalizedRect(x: 0.60, y: 0.50, width: 0.40, height: 0.50))
            ],
            isBuiltIn: true
        )
    }

    public static func quadrants() -> ZoneLayout {
        ZoneLayout(
            id: quadrantsID,
            name: "2×2 Quadrants",
            zones: [
                Zone(id: zoneUUID(5, 1), index: 1, rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 0.5)),
                Zone(id: zoneUUID(5, 2), index: 2, rect: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 0.5)),
                Zone(id: zoneUUID(5, 3), index: 3, rect: NormalizedRect(x: 0.0, y: 0.5, width: 0.5, height: 0.5)),
                Zone(id: zoneUUID(5, 4), index: 4, rect: NormalizedRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
            ],
            isBuiltIn: true
        )
    }

    public static func sixGrid() -> ZoneLayout {
        let w = 1.0 / 3.0
        return ZoneLayout(
            id: sixGridID,
            name: "3×2 Grid (6 Zones)",
            zones: [
                Zone(id: zoneUUID(6, 1), index: 1, rect: NormalizedRect(x: 0.0, y: 0.0, width: w, height: 0.5)),
                Zone(id: zoneUUID(6, 2), index: 2, rect: NormalizedRect(x: w, y: 0.0, width: w, height: 0.5)),
                Zone(id: zoneUUID(6, 3), index: 3, rect: NormalizedRect(x: 2 * w, y: 0.0, width: 1.0 - 2 * w, height: 0.5)),
                Zone(id: zoneUUID(6, 4), index: 4, rect: NormalizedRect(x: 0.0, y: 0.5, width: w, height: 0.5)),
                Zone(id: zoneUUID(6, 5), index: 5, rect: NormalizedRect(x: w, y: 0.5, width: w, height: 0.5)),
                Zone(id: zoneUUID(6, 6), index: 6, rect: NormalizedRect(x: 2 * w, y: 0.5, width: 1.0 - 2 * w, height: 0.5))
            ],
            isBuiltIn: true
        )
    }

    public static func leftFocus() -> ZoneLayout {
        ZoneLayout(
            id: leftFocusID,
            name: "Left Focus (70 / 30)",
            zones: [
                Zone(id: zoneUUID(7, 1), index: 1, name: "Main", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.70, height: 1.0)),
                Zone(id: zoneUUID(7, 2), index: 2, name: "Sidebar", rect: NormalizedRect(x: 0.70, y: 0.0, width: 0.30, height: 1.0))
            ],
            isBuiltIn: true
        )
    }

    private static func zoneUUID(_ layoutNum: Int, _ zoneNum: Int) -> UUID {
        let hex = String(format: "20000000-0000-4000-8000-%04d0000%04d", layoutNum, zoneNum)
        return UUID(uuidString: hex)!
    }
}
