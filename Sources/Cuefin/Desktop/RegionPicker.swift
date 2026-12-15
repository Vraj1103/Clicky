import AppKit

/// Draw a transparent selection over the live desktop. No pixels are captured until mouse-up.
@MainActor
final class RegionPicker {
    private var panels: [NSPanel] = []
    private var continuation: CheckedContinuation<CGRect, Error>?

    func select() async throws -> CGRect {
        try Task.checkCancellation()
        cancel()
        guard !NSScreen.screens.isEmpty else { throw AppIssue("No display is available.") }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                for screen in NSScreen.screens {
                    let panel = SelectorPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                              backing: .buffered, defer: false)
                    panel.level = .screenSaver
                    panel.isOpaque = false
                    panel.backgroundColor = .clear
                    panel.sharingType = .none
                    panel.hasShadow = false
                    panel.hidesOnDeactivate = false
                    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
                    let selector = SelectionView(frame: CGRect(origin: .zero, size: screen.frame.size))
                    selector.finish = { [weak self] region in self?.finish(region) }
                    panel.contentView = selector
                    panel.makeFirstResponder(selector)
                    panel.orderFrontRegardless()
                    if screen == NSScreen.underPointer { panel.makeKey() }
                    panels.append(panel)
                }
                NSCursor.crosshair.push()
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancel() }
        }
    }

    func cancel() { finish(nil) }

    private func finish(_ selection: CGRect?) {
        guard let continuation else { return }
        self.continuation = nil
        NSCursor.pop()
        for panel in panels { panel.orderOut(nil) }
        panels.removeAll()
        if let selection {
            continuation.resume(returning: selection)
        } else {
            continuation.resume(throwing: CancellationError())
        }
    }
}

private final class SelectorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class SelectionView: NSView {
    var finish: ((CGRect?) -> Void)?
    private var origin: CGPoint?
    private var selection: CGRect? { didSet { needsDisplay = true } }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func cancelOperation(_ sender: Any?) { finish?(nil) }
    override func rightMouseDown(with event: NSEvent) { finish?(nil) }

    override func mouseDown(with event: NSEvent) {
        origin = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let origin else { return }
        let p = convert(event.locationInWindow, from: nil)
        selection = CGRect(x: min(origin.x, p.x), y: min(origin.y, p.y),
                           width: abs(p.x - origin.x), height: abs(p.y - origin.y)).integral.intersection(bounds)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        guard let selection, selection.width >= 32, selection.height >= 32, let window else {
            self.selection = nil
            origin = nil
            NSSound.beep()
            return
        }
        finish?(window.convertToScreen(convert(selection, to: nil)))
    }

    override func draw(_ dirtyRect: NSRect) {
        let mask = NSBezierPath(rect: bounds)
        mask.windingRule = .evenOdd
        if let selection { mask.appendRect(selection) }
        NSColor.black.withAlphaComponent(0.4).setFill()
        mask.fill()
        if let selection {
            NSColor.white.setStroke()
            let outline = NSBezierPath(rect: selection)
            outline.lineWidth = 2
            outline.stroke()
        }
        let message = selection.map { "\(Int($0.width)) × \(Int($0.height))" } ?? "Drag to share an area   ·   Esc to cancel"
        let string = NSAttributedString(string: message, attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.white
        ])
        let size = string.size()
        let p = CGPoint(x: bounds.midX - size.width / 2, y: bounds.maxY - 90)
        NSColor.black.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: CGRect(origin: p, size: size).insetBy(dx: -16, dy: -10), xRadius: 16, yRadius: 16).fill()
        string.draw(at: p)
    }
}
