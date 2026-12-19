import AppKit
import CuefinCore
import SwiftUI

/// Only the visible card accepts input. All full-display surfaces, including
/// their pointers, marks and subtitles, remain noninteractive.
final class IllustratedPanel: NSPanel {
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }
    let turn: UUID
    private let available: CGRect

    init(frame: CGRect, bounds: CGRect, model: Companion, turn: UUID) {
        self.turn = turn
        available = bounds
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel, .resizable],
                   backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        sharingType = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        minSize = CGSize(width: min(360, bounds.width), height: min(364, bounds.height))
        maxSize = CGSize(width: min(1080, bounds.width), height: min(826, bounds.height))
        let view = NSHostingView(rootView: IllustratedCard(model: model, turn: turn))
        view.sizingOptions = []
        contentView = view
        setFrame(frame, display: true)
    }

    func resizeFromGrip(start: CGRect, delta: CGPoint) {
        let bounds = screen?.visibleFrame ?? available
        let w = min(maxSize.width, bounds.maxX - start.minX, max(minSize.width, start.width + delta.x))
        let h = min(maxSize.height, start.maxY - bounds.minY, max(minSize.height, start.height - delta.y))
        let next = CGRect(x: start.minX, y: start.maxY - h, width: w, height: h)
        if w >= minSize.width, h >= minSize.height { setFrame(next.integral, display: true) }
    }
}
