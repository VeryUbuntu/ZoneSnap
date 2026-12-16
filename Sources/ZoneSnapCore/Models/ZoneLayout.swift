import CoreGraphics
import Foundation

/// A complete zone layout template that can be assigned to one or more displays.
public struct ZoneLayout: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var zones: [Zone]
    public var gap: Double
    public var outerPadding: Double
    public var isBuiltIn: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        zones: [Zone],
        gap: Double = 8,
        outerPadding: Double = 8,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.zones = zones
        self.gap = gap
        self.outerPadding = outerPadding
        self.isBuiltIn = isBuiltIn
    }

    /// Resolves the target AX/CG frame for one or more zone IDs inside `usableFrameTopLeft`.
    public func targetFrame(
        forZoneIDs zoneIDs: [UUID],
        in usableFrameTopLeft: CGRect
    ) -> CGRect? {
        let matched = zones.filter { zoneIDs.contains($0.id) }
        guard let merged = Zone.mergedRect(for: matched) else { return nil }
        return merged.toScreenRect(
            in: usableFrameTopLeft,
            gap: gap,
            outerPadding: outerPadding
        )
    }

    /// Hit-tests a normalized top-left cursor point against zones in this layout.
    ///
    /// When `allowEdgeMerge` is enabled and the pointer hovers near the shared border of
    /// adjacent zones (within `edgeTolerance` in normalized screen units), all adjacent zones
    /// touched by that border band are returned so the user can merge them naturally.
    public func hitTest(
        normalizedPoint point: CGPoint,
        allowEdgeMerge: Bool = true,
        edgeTolerance: Double = 0.018
    ) -> [Zone] {
        let clampedPoint = CGPoint(
            x: min(max(point.x, 0), 1),
            y: min(max(point.y, 0), 1)
        )

        if allowEdgeMerge {
            let expandedMatches = zones.filter {
                $0.rect.containsExpanded(normalizedPoint: clampedPoint, tolerance: edgeTolerance)
            }
            if expandedMatches.count > 1 {
                return expandedMatches.sorted { $0.index < $1.index }
            }
        }

        let directMatches = zones.filter { $0.rect.contains(normalizedPoint: clampedPoint) }
        if let smallest = directMatches.min(by: { $0.rect.area < $1.rect.area }) {
            return [smallest]
        }

        // Fallback to nearest zone center if cursor is slightly in a gap
        if let nearest = zones.min(by: { lhs, rhs in
            let dL = hypot(Double(clampedPoint.x) - lhs.rect.midX, Double(clampedPoint.y) - lhs.rect.midY)
            let dR = hypot(Double(clampedPoint.x) - rhs.rect.midX, Double(clampedPoint.y) - rhs.rect.midY)
            return dL < dR
        }) {
            return [nearest]
        }

        return []
    }
}
