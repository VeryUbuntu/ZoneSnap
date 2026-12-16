import CoreGraphics
import Foundation

/// Snapshot of a live window discovered on screen via Accessibility APIs.
public struct LiveWindowInfo: Equatable, Hashable, Sendable {
    public let pid: Int32
    public let bundleIdentifier: String
    public let appName: String
    public let title: String
    /// Index of this window among standard windows belonging to the same app (0-based).
    public let windowIndex: Int
    /// Current window frame in AX/CG coordinates (top-left origin).
    public let frameAX: CGRect

    public init(
        pid: Int32,
        bundleIdentifier: String,
        appName: String,
        title: String,
        windowIndex: Int,
        frameAX: CGRect
    ) {
        self.pid = pid
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.title = title
        self.windowIndex = windowIndex
        self.frameAX = frameAX
    }
}

/// Persistent memory binding a specific application window to one or more Zones on a display.
///
/// Even if the bound app is closed during restore, this binding keeps its slot reserved
/// ("SnapBack style") so that other windows do not steal it, and when the app is opened later,
/// it automatically snaps into its remembered Zone(s).
public struct WindowZoneBinding: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var bundleIdentifier: String
    public var appName: String
    /// Window title observed when the user snapped or saved this window (used to distinguish
    /// multiple windows of the same app, such as different IDE workspaces or browser profiles).
    public var titlePattern: String
    public var windowIndex: Int
    public var displayUUID: String
    public var layoutID: UUID
    public var zoneIDs: [UUID]
    /// Fallback normalized rect in case the user deletes or replaces the original zone IDs.
    public var fallbackNormalizedRect: NormalizedRect
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        titlePattern: String,
        windowIndex: Int,
        displayUUID: String,
        layoutID: UUID,
        zoneIDs: [UUID],
        fallbackNormalizedRect: NormalizedRect,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.titlePattern = titlePattern
        self.windowIndex = windowIndex
        self.displayUUID = displayUUID
        self.layoutID = layoutID
        self.zoneIDs = zoneIDs
        self.fallbackNormalizedRect = fallbackNormalizedRect
        self.updatedAt = updatedAt
    }
}

/// An explicit named workspace snapshot (e.g. "Coding", "Writing", "Meeting").
public struct LayoutSnapshot: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var topologyKey: String
    public var displayLayoutIDs: [String: UUID]
    public var bindings: [WindowZoneBinding]
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        topologyKey: String,
        displayLayoutIDs: [String: UUID],
        bindings: [WindowZoneBinding],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.topologyKey = topologyKey
        self.displayLayoutIDs = displayLayoutIDs
        self.bindings = bindings
        self.createdAt = createdAt
    }
}
