import AppKit
import SwiftUI

/// Only explicit title surfaces initiate a window drag. Buttons, text fields
/// and scroll views keep their normal mouse handling in a nonactivating panel.
struct PanelDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> TitleDragView { TitleDragView() }
    func updateNSView(_ nsView: TitleDragView, context: Context) {}
}

final class TitleDragView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if event.clickCount == 2, let panel = window as? CompanionPanel {
            panel.toggleExpansion()
            return
        }
        window.performDrag(with: event)
    }
}

struct PanelResizeHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> CornerGripView { CornerGripView() }
    func updateNSView(_ nsView: CornerGripView, context: Context) {}
}

final class CornerGripView: NSView {
    private var drag: (start: CGRect, pointer: CGPoint)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        super.resetCursorRects()
        #if compiler(>=6)
        if #available(macOS 15.0, *) {
            addCursorRect(bounds, cursor: .frameResize(position: .bottomRight, directions: .all))
            return
        }
        #endif
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.tertiaryLabelColor.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1.6
        path.lineCapStyle = .round
        for offset in [CGFloat(6), 10] {
            path.move(to: CGPoint(x: bounds.maxX - offset, y: 2))
            path.line(to: CGPoint(x: bounds.maxX - 2, y: offset))
        }
        path.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        guard let panel = window else { return }
        drag = (panel.frame, panel.convertPoint(toScreen: event.locationInWindow))
        (panel as? CompanionPanel)?.beginGripResize()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let panel = window, let drag else { return }
        let location = panel.convertPoint(toScreen: event.locationInWindow)
        let delta = CGPoint(x: location.x - drag.pointer.x, y: location.y - drag.pointer.y)
        if let companion = panel as? CompanionPanel { companion.resizeFromGrip(start: drag.start, delta: delta) }
        if let card = panel as? IllustratedPanel { card.resizeFromGrip(start: drag.start, delta: delta) }
    }

    override func mouseUp(with event: NSEvent) {
        drag = nil
        (window as? CompanionPanel)?.endGripResize()
    }
}
