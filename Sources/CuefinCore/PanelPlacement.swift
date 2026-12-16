import Foundation

/// A user placement is relative to the usable top-left of one display. Global
/// display coordinates can change when a monitor is unplugged or rearranged.
package struct PanelPlacement: Codable, Equatable, Sendable {
    package static let minimum = CGSize(width: 380, height: 420)
    package static let standard = CGSize(width: 434, height: 658)
    package static let large = CGSize(width: 740, height: 820)

    package var display: UInt32
    package var size: CGSize
    private var left: CGFloat
    private var top: CGFloat

    package init(frame: CGRect, display: UInt32, usable: CGRect) {
        self.display = display
        size = frame.size
        left = frame.minX - usable.minX
        top = usable.maxY - frame.maxY
    }

    package static func bounded(_ size: CGSize, within limit: CGSize) -> CGSize {
        CGSize(width: min(limit.width, max(minimum.width, size.width.rounded())),
               height: min(limit.height, max(minimum.height, size.height.rounded())))
    }

    private static func fitted(_ size: CGSize, x: CGFloat, top: CGFloat, in usable: CGRect) -> CGRect {
        let safe = bounded(size, within: usable.size)
        let left = min(usable.maxX - safe.width, max(usable.minX, x.rounded()))
        let bottom = min(usable.maxY - safe.height, max(usable.minY, top.rounded() - safe.height))
        return CGRect(origin: CGPoint(x: left, y: bottom), size: safe)
    }

    /// Keep the original custom size available when the user collapses the panel.
    package func frame(in usable: CGRect, expanded: Bool = false) -> CGRect {
        let target = expanded ? CGSize(width: max(size.width, Self.large.width),
                                       height: max(size.height, Self.large.height)) : size
        return Self.fitted(target, x: usable.minX + left, top: usable.maxY - top, in: usable)
    }

    /// Automatic placement is used only until the user arranges the panel.
    package static func initial(in usable: CGRect, anchorX: CGFloat, size: CGSize = standard,
                                avoiding point: CGPoint? = nil) -> CGRect {
        let rect = fitted(size, x: anchorX - size.width / 2, top: usable.maxY, in: usable)
        guard let point, rect.insetBy(dx: -38, dy: -38).contains(point) else { return rect }
        let x = point.x > usable.midX ? usable.minX : usable.maxX - rect.width
        return CGRect(origin: CGPoint(x: x, y: rect.minY), size: rect.size)
    }

    /// Keep the opposite corner fixed during a bottom-right grip drag. Use the
    /// original pointer and frame throughout so the mouse never accelerates.
    package static func resized(from start: CGRect, delta: CGPoint, in usable: CGRect) -> CGRect {
        let available = CGSize(width: max(minimum.width, usable.maxX - start.minX),
                               height: max(minimum.height, start.maxY - usable.minY))
        let wanted = CGSize(width: start.width + delta.x, height: start.height - delta.y)
        return fitted(bounded(wanted, within: available), x: start.minX, top: start.maxY, in: usable)
    }
}
