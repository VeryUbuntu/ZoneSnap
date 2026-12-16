import Foundation

/// Pure layout-editing operations backing the visual FancyZones-style layout editor.
public enum GridSplitter {
    /// Splits a zone vertically (into Left + Right) at the given relative ratio inside that zone.
    public static func splitVertically(
        layout: ZoneLayout,
        zoneID: UUID,
        ratio: Double = 0.5
    ) -> ZoneLayout {
        var updated = layout
        guard let idx = updated.zones.firstIndex(where: { $0.id == zoneID }) else { return layout }
        let clampedRatio = min(max(ratio, 0.15), 0.85)
        let original = updated.zones[idx]
        let leftWidth = original.rect.width * clampedRatio
        let rightWidth = original.rect.width - leftWidth

        guard leftWidth >= 0.05, rightWidth >= 0.05 else { return layout }

        var leftZone = original
        leftZone.rect = NormalizedRect(
            x: original.rect.x,
            y: original.rect.y,
            width: leftWidth,
            height: original.rect.height
        )
        let rightZone = Zone(
            id: UUID(),
            index: original.index + 1,
            name: nil,
            rect: NormalizedRect(
                x: original.rect.x + leftWidth,
                y: original.rect.y,
                width: rightWidth,
                height: original.rect.height
            )
        )

        updated.zones[idx] = leftZone
        updated.zones.insert(rightZone, at: idx + 1)
        updated.zones = reindex(updated.zones)
        return updated
    }

    /// Splits a zone horizontally (into Top + Bottom) at the given relative ratio inside that zone.
    public static func splitHorizontally(
        layout: ZoneLayout,
        zoneID: UUID,
        ratio: Double = 0.5
    ) -> ZoneLayout {
        var updated = layout
        guard let idx = updated.zones.firstIndex(where: { $0.id == zoneID }) else { return layout }
        let clampedRatio = min(max(ratio, 0.15), 0.85)
        let original = updated.zones[idx]
        let topHeight = original.rect.height * clampedRatio
        let bottomHeight = original.rect.height - topHeight

        guard topHeight >= 0.05, bottomHeight >= 0.05 else { return layout }

        var topZone = original
        topZone.rect = NormalizedRect(
            x: original.rect.x,
            y: original.rect.y,
            width: original.rect.width,
            height: topHeight
        )
        let bottomZone = Zone(
            id: UUID(),
            index: original.index + 1,
            name: nil,
            rect: NormalizedRect(
                x: original.rect.x,
                y: original.rect.y + topHeight,
                width: original.rect.width,
                height: bottomHeight
            )
        )

        updated.zones[idx] = topZone
        updated.zones.insert(bottomZone, at: idx + 1)
        updated.zones = reindex(updated.zones)
        return updated
    }

    /// Removes a zone (keeping at least one zone in the layout).
    public static func deleteZone(layout: ZoneLayout, zoneID: UUID) -> ZoneLayout {
        guard layout.zones.count > 1 else { return layout }
        var updated = layout
        updated.zones.removeAll { $0.id == zoneID }
        updated.zones = reindex(updated.zones)
        return updated
    }

    /// Adds a custom rectangular zone to the layout.
    public static func addZone(layout: ZoneLayout, rect: NormalizedRect) -> ZoneLayout {
        var updated = layout
        let clamped = rect.clamped()
        updated.zones.append(Zone(id: UUID(), index: updated.zones.count + 1, rect: clamped))
        updated.zones = reindex(updated.zones)
        return updated
    }

    /// Updates a zone's rectangle, optionally snapping coordinates to a percentage grid (e.g. 0.02 = 2%).
    public static func updateZoneRect(
        layout: ZoneLayout,
        zoneID: UUID,
        newRect: NormalizedRect,
        snapStep: Double = 0.01
    ) -> ZoneLayout {
        var updated = layout
        guard let idx = updated.zones.firstIndex(where: { $0.id == zoneID }) else { return layout }

        func snap(_ value: Double) -> Double {
            guard snapStep > 0 else { return value }
            return (value / snapStep).rounded() * snapStep
        }

        let snapped = NormalizedRect(
            x: snap(newRect.x),
            y: snap(newRect.y),
            width: max(0.08, snap(newRect.width)),
            height: max(0.08, snap(newRect.height))
        ).clamped()

        updated.zones[idx].rect = snapped
        return updated
    }

    /// Moves a shared vertical divider at `oldX` to `newX` for all zones whose left or right edge
    /// aligns with `oldX` (within `tolerance`), giving FancyZones-style linked grid resizing.
    public static func moveSharedVerticalEdge(
        layout: ZoneLayout,
        from oldX: Double,
        to newX: Double,
        tolerance: Double = 0.012
    ) -> ZoneLayout {
        let minWidth = 0.04
        let clampedNewX = min(max(newX, minWidth), 1.0 - minWidth)
        var updated = layout

        // Verify no affected zone would collapse below minimum width
        for zone in updated.zones {
            let touchesRight = abs(zone.rect.maxX - oldX) <= tolerance
            let touchesLeft = abs(zone.rect.minX - oldX) <= tolerance
            if touchesRight && (clampedNewX - zone.rect.minX) < minWidth { return layout }
            if touchesLeft && (zone.rect.maxX - clampedNewX) < minWidth { return layout }
        }

        for i in updated.zones.indices {
            var rect = updated.zones[i].rect
            if abs(rect.maxX - oldX) <= tolerance {
                rect.width = clampedNewX - rect.minX
                updated.zones[i].rect = rect.clamped()
            } else if abs(rect.minX - oldX) <= tolerance {
                let right = rect.maxX
                rect.x = clampedNewX
                rect.width = right - clampedNewX
                updated.zones[i].rect = rect.clamped()
            }
        }
        return updated
    }

    /// Moves a shared horizontal divider at `oldY` to `newY` for all zones aligned with `oldY`.
    public static func moveSharedHorizontalEdge(
        layout: ZoneLayout,
        from oldY: Double,
        to newY: Double,
        tolerance: Double = 0.012
    ) -> ZoneLayout {
        let minHeight = 0.05
        let clampedNewY = min(max(newY, minHeight), 1.0 - minHeight)
        var updated = layout

        for zone in updated.zones {
            let touchesBottom = abs(zone.rect.maxY - oldY) <= tolerance
            let touchesTop = abs(zone.rect.minY - oldY) <= tolerance
            if touchesBottom && (clampedNewY - zone.rect.minY) < minHeight { return layout }
            if touchesTop && (zone.rect.maxY - clampedNewY) < minHeight { return layout }
        }

        for i in updated.zones.indices {
            var rect = updated.zones[i].rect
            if abs(rect.maxY - oldY) <= tolerance {
                rect.height = clampedNewY - rect.minY
                updated.zones[i].rect = rect.clamped()
            } else if abs(rect.minY - oldY) <= tolerance {
                let bottom = rect.maxY
                rect.y = clampedNewY
                rect.height = bottom - clampedNewY
                updated.zones[i].rect = rect.clamped()
            }
        }
        return updated
    }

    /// Sorts zones top-to-bottom, left-to-right and assigns 1-based sequential indices.
    public static func reindex(_ zones: [Zone]) -> [Zone] {
        let sorted = zones.sorted { lhs, rhs in
            if abs(lhs.rect.y - rhs.rect.y) > 0.05 {
                return lhs.rect.y < rhs.rect.y
            }
            return lhs.rect.x < rhs.rect.x
        }
        return sorted.enumerated().map { idx, zone in
            var copy = zone
            copy.index = idx + 1
            return copy
        }
    }
}
