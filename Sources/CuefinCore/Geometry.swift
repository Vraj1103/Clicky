#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// All model coordinates use a 1000 × 1000 canvas with a top-left origin on each supplied image.
/// The desktop, including displays to the left of or above the main one, uses AppKit points.
public struct Canvas: Equatable, Sendable {
    public let frame: CGRect

    public init(frame: CGRect) { self.frame = frame }

    public func desktopPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: frame.minX + frame.width * point.x / 1000,
                y: frame.maxY - frame.height * point.y / 1000)
    }

    public func modelPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - frame.minX) * 1000 / frame.width,
                y: (frame.maxY - point.y) * 1000 / frame.height)
    }

    public func desktopRect(_ region: CGRect) -> CGRect {
        let start = desktopPoint(CGPoint(x: region.minX, y: region.maxY))
        return CGRect(origin: start, size: CGSize(width: region.width * frame.width / 1000,
                                                  height: region.height * frame.height / 1000))
    }

    /// Image pixels for ScreenCaptureKit. Use even dimensions and never upscale a small crop.
    public func rasterSize(scale: CGFloat, longestSide: CGFloat = 1568) -> CGSize {
        let ratio = min(scale, longestSide / max(1, frame.width, frame.height))
        func size(_ value: CGFloat) -> CGFloat { max(2, (value * ratio / 2).rounded(.down) * 2) }
        return CGSize(width: size(frame.width), height: size(frame.height))
    }

    /// Top-left local coordinates used by ScreenCaptureKit's sourceRect.
    public func sourceRect(in screen: CGRect) -> CGRect {
        CGRect(x: frame.minX - screen.minX, y: screen.maxY - frame.maxY,
               width: frame.width, height: frame.height)
    }
}

public struct ScreenImage: Sendable {
    public let index: Int
    public let jpeg: Data
    public let cursor: CGPoint?

    public init(index: Int, jpeg: Data, cursor: CGPoint? = nil) {
        self.index = index
        self.jpeg = jpeg
        self.cursor = cursor
    }

    var description: String {
        var text = "Image \(index). Top left (0,0), bottom right (1000,1000)."
        if let cursor, cursor.x.isFinite, cursor.y.isFinite,
           (0...1000).contains(cursor.x), (0...1000).contains(cursor.y) {
            text += " The user's pointer is at (\(Int(cursor.x.rounded())),\(Int(cursor.y.rounded())))."
        }
        return text
    }
}
