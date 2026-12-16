import CoreGraphics
import Foundation

/// Value-type description of a physical display, normalizing macOS AppKit coordinates
/// (bottom-left origin on primary display) and Accessibility/CG coordinates (top-left origin).
public struct DisplayDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { uuid }
    public let displayID: UInt32
    public let uuid: String
    public let name: String
    /// Full display frame in AppKit coordinates (bottom-left origin).
    public let frameAppKit: CGRect
    /// Usable display frame (excluding menu bar & Dock) in AppKit coordinates.
    public let visibleFrameAppKit: CGRect
    /// Full display frame in AX / CG coordinates (top-left origin on primary display).
    public let frameAX: CGRect
    /// Usable display frame in AX / CG coordinates (top-left origin on primary display).
    public let visibleFrameAX: CGRect
    public let isPrimary: Bool

    public init(
        displayID: UInt32,
        uuid: String,
        name: String,
        frameAppKit: CGRect,
        visibleFrameAppKit: CGRect,
        primaryScreenHeight: CGFloat,
        isPrimary: Bool
    ) {
        self.displayID = displayID
        self.uuid = uuid
        self.name = name
        self.frameAppKit = frameAppKit
        self.visibleFrameAppKit = visibleFrameAppKit
        self.frameAX = CoordinateConverter.appKitToAX(frameAppKit, primaryScreenHeight: primaryScreenHeight)
        self.visibleFrameAX = CoordinateConverter.appKitToAX(visibleFrameAppKit, primaryScreenHeight: primaryScreenHeight)
        self.isPrimary = isPrimary
    }

    /// Converts an AX/CG global point into normalized `[0, 1]` coordinates relative to `visibleFrameAX`.
    public func normalizedPoint(fromAXPoint point: CGPoint) -> CGPoint {
        guard visibleFrameAX.width > 0, visibleFrameAX.height > 0 else { return .zero }
        let nx = (point.x - visibleFrameAX.origin.x) / visibleFrameAX.width
        let ny = (point.y - visibleFrameAX.origin.y) / visibleFrameAX.height
        return CGPoint(
            x: min(max(nx, 0), 1),
            y: min(max(ny, 0), 1)
        )
    }

    public func contains(axPoint point: CGPoint) -> Bool {
        frameAX.contains(point)
    }
}

/// Pure geometric conversions between macOS AppKit coordinates and Accessibility/CoreGraphics coordinates.
public enum CoordinateConverter {
    /// Converts a rect from AppKit global coordinates (origin at bottom-left of primary screen, +Y up)
    /// to Accessibility / CoreGraphics coordinates (origin at top-left of primary screen, +Y down).
    public static func appKitToAX(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryScreenHeight - rect.origin.y - rect.size.height,
            width: rect.size.width,
            height: rect.size.height
        )
    }

    /// Converts a rect from Accessibility / CoreGraphics coordinates back to AppKit global coordinates.
    public static func axToAppKit(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryScreenHeight - rect.origin.y - rect.size.height,
            width: rect.size.width,
            height: rect.size.height
        )
    }

    /// Converts a point from AppKit global coordinates to Accessibility / CoreGraphics coordinates.
    public static func appKitPointToAX(_ point: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    /// Converts a point from Accessibility / CoreGraphics coordinates to AppKit global coordinates.
    public static func axPointToAppKit(_ point: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    /// Computes a deterministic topology fingerprint for a set of connected displays.
    public static func topologyKey(for displays: [DisplayDescriptor]) -> String {
        displays
            .map(\.uuid)
            .sorted()
            .joined(separator: "+")
    }
}
