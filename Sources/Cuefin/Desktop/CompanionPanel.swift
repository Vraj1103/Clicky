import AppKit
import CuefinCore
import SwiftUI

/// The chat window can become key without activating Cuefin. The separate
/// guidance overlays remain click-through and are never draggable.
@MainActor
final class CompanionPanel: NSPanel, NSWindowDelegate {
    private static let storageKey = "cuefin.panelPlacement.v1"
    private let model: Companion
    private var placement: PanelPlacement?
    private var beforeExpansion: PanelPlacement?
    private var arranging = false
    private(set) var draggingGrip = false

    var savedScreen: NSScreen? {
        guard let display = placement?.display else { return nil }
        return NSScreen.screens.first { $0.displayID == display }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(model: Companion) {
        self.model = model
        if let data = model.defaults?.data(forKey: Self.storageKey) {
            placement = try? JSONDecoder().decode(PanelPlacement.self, from: data)
        }
        super.init(contentRect: CGRect(origin: .zero, size: PanelPlacement.standard),
                   styleMask: [.nonactivatingPanel, .borderless, .resizable], backing: .buffered, defer: false)
        animationBehavior = .utilityWindow
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        level = .statusBar
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        sharingType = .none
        isMovable = true
        isMovableByWindowBackground = false
        minSize = PanelPlacement.minimum
        let host = NSHostingView(rootView: Panel(model: model))
        host.sizingOptions = []
        contentView = host
        delegate = self
    }

    static func usable(_ screen: NSScreen) -> CGRect {
        screen.visibleFrame.insetBy(dx: 8, dy: 8)
    }

    private func apply(_ target: CGRect, in usable: CGRect) {
        arranging = true
        defer { arranging = false }
        minSize = PanelPlacement.bounded(PanelPlacement.minimum, within: usable.size)
        if frame != target { setFrame(target, display: true) }
    }

    func present(on screen: NSScreen, anchorX: CGFloat) {
        let usable = Self.usable(screen)
        let saved = beforeExpansion ?? placement
        let target: CGRect
        if let saved, saved.display == screen.displayID {
            target = saved.frame(in: usable, expanded: model.expanded)
        } else {
            var point: CGPoint?
            if let drawing = model.drawing, let mark = drawing.marks.first,
               let area = drawing.areas.first(where: { $0.index == mark.screen && $0.id == screen.displayID }) {
                point = area.canvas.desktopPoint(mark.target)
            }
            let size = model.expanded ? PanelPlacement.large : (saved?.size ?? PanelPlacement.standard)
            target = PanelPlacement.initial(in: usable, anchorX: anchorX, size: size, avoiding: point)
        }
        if !inLiveResize && !draggingGrip { apply(target, in: usable) }
        makeKeyAndOrderFront(nil)
    }

    func resetPlacement() {
        beforeExpansion = nil
        placement = nil
        model.expanded = false
        model.defaults?.removeObject(forKey: Self.storageKey)
    }

    func toggleExpansion() {
        guard let screen else { return }
        let usable = Self.usable(screen)
        if !model.expanded {
            beforeExpansion = PanelPlacement(frame: frame, display: screen.displayID, usable: usable)
        }
        model.expanded.toggle()
        if let beforeExpansion {
            apply(beforeExpansion.frame(in: usable, expanded: model.expanded), in: usable)
        }
        if !model.expanded { beforeExpansion = nil }
    }

    /// Persist only user adjustments. Showing an answer, changing routes and
    /// automatically avoiding a mark must not overwrite the user's layout.
    private func remember(resize: Bool) {
        guard !arranging, isVisible, let screen else { return }
        let usable = Self.usable(screen)
        var saved = PanelPlacement(frame: frame, display: screen.displayID, usable: usable)
        if resize {
            model.expanded = false
            beforeExpansion = nil
        } else if let original = beforeExpansion {
            saved.size = original.size
            beforeExpansion = saved
        }
        guard placement != saved else { return }
        placement = saved
        if let data = try? JSONEncoder().encode(saved) {
            model.defaults?.set(data, forKey: Self.storageKey)
        }
    }

    func windowDidMove(_ notification: Notification) {
        if !inLiveResize && !draggingGrip { remember(resize: false) }
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        remember(resize: true)
    }

    func beginGripResize() { draggingGrip = true }

    func resizeFromGrip(start: CGRect, delta: CGPoint) {
        guard draggingGrip, let screen else { return }
        let usable = Self.usable(screen)
        apply(PanelPlacement.resized(from: start, delta: delta, in: usable), in: usable)
    }

    func endGripResize() {
        guard draggingGrip else { return }
        draggingGrip = false
        remember(resize: true)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if mods == [.command] {
            let actions = ["a": "selectAll:", "v": "paste:", "c": "copy:", "x": "cut:", "z": "undo:"]
            if let selector = actions[event.charactersIgnoringModifiers ?? ""],
               NSApp.sendAction(NSSelectorFromString(selector), to: nil, from: self) { return true }
            if event.charactersIgnoringModifiers == "w" { orderOut(nil); return true }
            if event.charactersIgnoringModifiers == "q" { NSApp.terminate(nil); return true }
        }
        if mods == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "z" {
            return NSApp.sendAction(NSSelectorFromString("redo:"), to: nil, from: self)
        }
        return super.performKeyEquivalent(with: event)
    }
}
