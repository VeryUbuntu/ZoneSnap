import CoreGraphics
import Foundation

/// A rectangle expressed in normalized coordinates `[0, 1]` relative to a display's usable frame,
/// using a top-left origin (`x = 0` is left, `y = 0` is top).
public struct NormalizedRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width * 0.5 }
    public var midY: Double { y + height * 0.5 }
    public var area: Double { max(0, width) * max(0, height) }

    public func clamped() -> NormalizedRect {
        let clampedX = min(max(x, 0), 1)
        let clampedY = min(max(y, 0), 1)
        let clampedMaxX = min(max(maxX, clampedX + 0.02), 1)
        let clampedMaxY = min(max(maxY, clampedY + 0.02), 1)
        return NormalizedRect(
            x: clampedX,
            y: clampedY,
            width: max(0.02, clampedMaxX - clampedX),
            height: max(0.02, clampedMaxY - clampedY)
        )
    }

    public func contains(normalizedPoint point: CGPoint) -> Bool {
        Double(point.x) >= minX &&
        Double(point.x) <= maxX &&
        Double(point.y) >= minY &&
        Double(point.y) <= maxY
    }

    /// Returns whether `point` falls inside this rect expanded by `tolerance` in normalized units.
    public func containsExpanded(normalizedPoint point: CGPoint, tolerance: Double) -> Bool {
        Double(point.x) >= minX - tolerance &&
        Double(point.x) <= maxX + tolerance &&
        Double(point.y) >= minY - tolerance &&
        Double(point.y) <= maxY + tolerance
    }

    public func union(with other: NormalizedRect) -> NormalizedRect {
        let newMinX = min(minX, other.minX)
        let newMinY = min(minY, other.minY)
        let newMaxX = max(maxX, other.maxX)
        let newMaxY = max(maxY, other.maxY)
        return NormalizedRect(
            x: newMinX,
            y: newMinY,
            width: newMaxX - newMinX,
            height: newMaxY - newMinY
        )
    }

    /// Converts this normalized rect into concrete top-left screen coordinates (AX / CG space),
    /// applying outer screen padding and half-gaps on interior edges.
    public func toScreenRect(
        in usableFrameTopLeft: CGRect,
        gap: Double = 8,
        outerPadding: Double = 8
    ) -> CGRect {
        let insetUsable = usableFrameTopLeft.insetBy(dx: outerPadding, dy: outerPadding)
        guard insetUsable.width > 0, insetUsable.height > 0 else {
            return usableFrameTopLeft
        }

        let rawX = insetUsable.origin.x + CGFloat(x) * insetUsable.width
        let rawY = insetUsable.origin.y + CGFloat(y) * insetUsable.height
        let rawW = CGFloat(width) * insetUsable.width
        let rawH = CGFloat(height) * insetUsable.height

        let halfGap = CGFloat(gap) * 0.5
        let leftInset: CGFloat = minX > 0.001 ? halfGap : 0
        let rightInset: CGFloat = maxX < 0.999 ? halfGap : 0
        let topInset: CGFloat = minY > 0.001 ? halfGap : 0
        let bottomInset: CGFloat = maxY < 0.999 ? halfGap : 0

        let finalX = rawX + leftInset
        let finalY = rawY + topInset
        let finalW = max(80, rawW - leftInset - rightInset)
        let finalH = max(80, rawH - topInset - bottomInset)

        return CGRect(
            x: finalX.rounded(),
            y: finalY.rounded(),
            width: finalW.rounded(),
            height: finalH.rounded()
        )
    }
}

/// A single snapping zone inside a layout.
public struct Zone: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var index: Int
    public var name: String?
    public var rect: NormalizedRect

    public init(
        id: UUID = UUID(),
        index: Int,
        name: String? = nil,
        rect: NormalizedRect
    ) {
        self.id = id
        self.index = index
        self.name = name
        self.rect = rect
    }

    public var displayLabel: String {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        return "Zone \(index)"
    }

    public static func mergedRect(for zones: [Zone]) -> NormalizedRect? {
        guard var combined = zones.first?.rect else { return nil }
        for zone in zones.dropFirst() {
            combined = combined.union(with: zone.rect)
        }
        return combined
    }
}
