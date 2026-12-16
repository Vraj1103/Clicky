import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// A decorative overlay path in global AppKit points. Keep the real pointer and target clear.
public struct PointerFlight: Sendable {
    public static let duration: TimeInterval = 0.55
    public let origin: CGPoint
    public let target: CGPoint
    public let display: CGRect
    public let start: TimeInterval

    public init(origin: CGPoint, target: CGPoint, display: CGRect, start: TimeInterval) {
        self.origin = origin
        self.target = target
        self.display = display
        self.start = start
    }

    public var flipX: Bool { display.maxX - target.x < 54 }
    public var flipY: Bool { target.y - display.minY < 54 }
    public var landing: CGPoint {
        CGPoint(x: target.x + (flipX ? -27 : 27), y: target.y + (flipY ? 27 : -27))
    }

    public func position(at time: TimeInterval, reduceMotion: Bool = false) -> CGPoint {
        guard !reduceMotion, time < start + Self.duration else { return landing }
        let factor = min(1, max(0, (time - start) / Self.duration))
        let t = 1 - pow(1 - factor, 3)
        let dx = landing.x - origin.x
        let dy = landing.y - origin.y
        let arc = min(105, hypot(dx, dy) * 0.22)
        return CGPoint(x: origin.x + dx * t, y: origin.y + dy * t + arc * 4 * t * (1 - t))
    }
}
