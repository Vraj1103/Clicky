import AppKit
import CuefinCore
import SwiftUI

final class PassthroughPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init<V: View>(frame: CGRect, level: NSWindow.Level, content: V) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.level = level
        sharingType = .none
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSHostingView(rootView: content)
        view.sizingOptions = []
        contentView = view
        setFrame(frame, display: true)
    }

    func show(at frame: CGRect) {
        if self.frame != frame { setFrame(frame, display: true) }
        if !isVisible { orderFrontRegardless() }
    }

    func hide() { if isVisible { orderOut(nil) } }
}

@MainActor
final class OverlayController {
    private let model: Companion
    private let face = CursorFace()
    private let followUps = FollowUpPanels()
    private let shortcuts: Shortcuts
    private lazy var pointer = PassthroughPanel(frame: CGRect(x: 0, y: 0, width: 52, height: 52),
        level: NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 4), content: CursorView(face: face))
    private lazy var badge = PassthroughPanel(frame: CGRect(x: 0, y: 0, width: 275, height: 70),
        level: .statusBar, content: LiveBadge(model: model))
    private lazy var caption = PassthroughPanel(frame: CGRect(x: 0, y: 0, width: 600, height: 138),
        level: .statusBar, content: Captions(model: model))
    private var canvases: [PassthroughPanel] = []
    private var illustration: IllustratedPanel?
    private var drawingID: UUID?
    private var timer: Timer?
    private var monitor: Any?
    private var position: CGPoint?
    private var flight: PointerFlight?
    private var canCancel = false
    private var hoverStart: TimeInterval?
    private var didHover = false
    private var refreshInterval = 0.0
    private var nextBlink: TimeInterval = 0
    private var lastPoint = CGPoint.zero
    private var activeScreen: NSScreen?
    private var previousPhase: Phase = .ready
    var showAtNotch: ((NSScreen) -> Void)?

    init(model: Companion, shortcuts: Shortcuts) {
        self.model = model
        self.shortcuts = shortcuts
    }

    func start() {
        schedule(hertz: 30)
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel, .leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.review == nil else { return }
                if self.model.floatingSuggestions != nil { self.model.floatingSuggestions = nil }
                self.model.screenChanged()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        removeDrawing()
        pointer.hide()
        badge.hide()
        caption.hide()
        followUps.hide()
    }

    private func schedule(hertz: Double) {
        let interval = 1 / hertz
        guard interval != refreshInterval else { return }
        refreshInterval = interval
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = interval * 0.15
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func layoutChanged() {
        model.floatingSuggestions = nil
        followUps.hide()
        model.screenChanged()
        if model.review != nil { model.decline() }
        activeScreen = nil
        removeDrawing()
    }

    private func tick() {
        if canCancel != model.canCancel {
            canCancel = model.canCancel
            shortcuts.setCancellation(canCancel)
        }
        if (!model.preferences.onboarded && model.drawing?.lesson?.example != true) || model.paused || model.phase == .selecting {
            pointer.hide()
            badge.hide()
            caption.hide()
            followUps.hide()
            if drawingID != nil { removeDrawing() }
            schedule(hertz: 12)
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let mouse = NSEvent.mouseLocation
        let moved = mouse != lastPoint
        if moved || activeScreen == nil || previousPhase != model.phase {
            activeScreen = NSScreen.underPointer
            previousPhase = model.phase
        }
        lastPoint = mouse
        guard let screen = activeScreen else { return }
        let tint = model.preferences.cursorColor
        if face.color != tint { face.color = tint }
        if drawingID != model.drawing?.id {
            removeDrawing(keeping: model.drawing?.lesson?.turn)
            if let drawing = model.drawing { installDrawing(drawing, start: mouse, time: now) }
        }
        checkHover(mouse, on: screen, now: now)
        let showingCursor = model.preferences.cursorAlways || model.canCancel
        if showingCursor {
            updatePointer(mouse: mouse, time: now, screen: screen)
        } else { pointer.hide(); position = nil }
        showFeedback(screen)
        followUps.update(model: model, on: screen, avoiding: flight?.target)
        let inFlight = flight.map { now - $0.start < PointerFlight.duration } ?? false
        let moving = (showingCursor && (moved || inFlight)) || face.blink
        schedule(hertz: moving ? 60 : (showingCursor || model.isBusy || model.preferences.hoverNotch ? 24 : 10))
    }

    private func checkHover(_ mouse: CGPoint, on screen: NSScreen, now: TimeInterval) {
        guard model.preferences.hoverNotch && !model.isBusy && abs(mouse.x - screen.frame.midX) < 90 &&
              mouse.y >= screen.frame.maxY - max(7, screen.safeAreaInsets.top) else {
            hoverStart = nil
            didHover = false
            return
        }
        if hoverStart == nil { hoverStart = now }
        if let hoverStart, !didHover, now - hoverStart > 0.36, !model.panelVisible() {
            didHover = true
            showAtNotch?(screen)
        }
    }

    private func showFeedback(_ screen: NSScreen) {
        let frame = screen.visibleFrame
        let compact = !model.panelVisible()
        if model.isBusy && compact {
            badge.show(at: CGRect(x: frame.midX - 137, y: frame.maxY - 71, width: 275, height: 70).integral)
        } else { badge.hide() }
        let hasText = model.phase == .listening ? !model.currentQuestion.isEmpty : !model.caption.isEmpty
        if compact && hasText && model.preferences.showSubtitles && model.drawing?.lesson == nil {
            let width = min(640, frame.width - 32)
            var rect = CGRect(x: frame.midX - width/2, y: frame.minY + 22, width: width, height: 138)
            if let flight, rect.insetBy(dx: -30, dy: -35).contains(flight.target) {
                rect.origin.y = frame.maxY - rect.height - (model.isBusy ? 80 : 22)
            }
            caption.show(at: rect.integral)
        } else { caption.hide() }
    }

    private func updatePointer(mouse: CGPoint, time: TimeInterval, screen: NSScreen) {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let busy = model.isBusy && model.phase != .listening
        if face.busy != busy { face.busy = busy }
        if face.listening != (model.phase == .listening) { face.listening = model.phase == .listening }
        if time - nextBlink >= 0.12 { nextBlink = time + Double.random(in: 3...7) }
        let blink = !reduced && time >= nextBlink
        if face.blink != blink { face.blink = blink }
        var point: CGPoint
        var bounds = screen.frame
        let flipX = flight?.flipX ?? false
        let flipY = flight?.flipY ?? false
        if face.flipX != flipX { face.flipX = flipX }
        if face.flipY != flipY { face.flipY = flipY }
        if let flight {
            point = flight.position(at: time, reduceMotion: reduced)
            // Do not clamp to the destination display while the cursor is still crossing screens.
            bounds = reduced || time >= flight.start + PointerFlight.duration
                ? flight.display : screen.frame.union(flight.display)
        } else {
            let target = CGPoint(x: mouse.x + (mouse.x > bounds.maxX - 65 ? -35 : 37),
                                 y: mouse.y + (mouse.y < bounds.minY + 64 ? 35 : -37))
            let old = position ?? target
            let factor = reduced || hypot(old.x - target.x, old.y - target.y) > 220 ? 1.0 : 0.44
            point = CGPoint(x: old.x + (target.x - old.x) * factor, y: old.y + (target.y - old.y) * factor)
        }
        position = point
        let gaze = flight?.target ?? mouse
        let look = CGSize(width: ((gaze.x - point.x) / (flipX ? -30 : 30)).clamped,
                          height: ((point.y - gaze.y) / (flipY ? -30 : 30)).clamped)
        if abs(look.width - face.looking.width) > 0.12 || abs(look.height - face.looking.height) > 0.12 {
            face.looking = look
        }
        let x = max(bounds.minX, min(bounds.maxX - 52, point.x - 26))
        let y = max(bounds.minY, min(bounds.maxY - 52, point.y - 26))
        pointer.show(at: CGRect(x: x.rounded(), y: y.rounded(), width: 52, height: 52))
    }

    private func installDrawing(_ drawing: Drawing, start: CGPoint, time: TimeInterval) {
        drawingID = drawing.id
        guard drawing.areas.allSatisfy(\.stillConnected) else { model.clearDrawing(); return }
        for area in drawing.areas where drawing.marks.contains(where: { $0.screen == area.index }) {
            let content = MarkLayer(drawing: drawing, display: area.display, color: model.preferences.cursorColor.tint)
            let overlay = PassthroughPanel(frame: area.display,
                level: NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1), content: content)
            overlay.orderFrontRegardless()
            canvases.append(overlay)
        }
        if let mark = drawing.marks.first, let area = drawing.areas.first(where: { $0.index == mark.screen }) {
            flight = PointerFlight(origin: position ?? start, target: area.canvas.desktopPoint(mark.target),
                                   display: area.display, start: time)
        }
        if let frame = drawing.lesson { installBoard(frame, drawing: drawing) }
    }

    private func installBoard(_ lesson: LessonFrame, drawing: Drawing) {
        let area = drawing.areas.first { $0.index == drawing.marks.first?.screen }
        let attached = NSScreen.screens.first { $0.displayID == (area?.id ?? lesson.displayID) }
        guard let screen = attached ?? NSScreen.underPointer else { return }
        let display = screen.frame
        func local(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX - display.minX, y: display.maxY - rect.maxY, width: rect.width, height: rect.height)
        }
        var avoid = NSApp.windows.filter { $0 is CompanionPanel && $0.isVisible }.map {
            local($0.frame).insetBy(dx: -12, dy: -12)
        }
        var anchor: CGPoint?
        if let area, let first = drawing.marks.first {
            let p = area.canvas.desktopPoint(first.target)
            anchor = CGPoint(x: p.x - display.minX, y: display.maxY - p.y)
            for mark in drawing.marks {
                let a = area.canvas.desktopPoint(mark.start)
                let b = area.canvas.desktopPoint(mark.end)
                let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
                let margin = min(250, CGFloat(mark.label?.count ?? 0) * 8 + 24)
                avoid.append(local(rect).insetBy(dx: -max(50, margin), dy: -66))
            }
        }
        let bounds = local(screen.visibleFrame).insetBy(dx: 22, dy: 22)
        let size = lesson.explanation.illustrated ? CGSize(width: 574, height: 464) : CGSize(width: 438, height: 235)
        let card = ExplanationPlacement.card(in: bounds, size: size, avoiding: avoid)
        if lesson.explanation.illustrated {
            if let illustration, illustration.turn == lesson.turn, illustration.isVisible { return }
            let rect = CGRect(x: display.minX + card.minX, y: display.maxY - card.maxY,
                              width: card.width, height: card.height)
            let panel = IllustratedPanel(frame: rect, bounds: screen.visibleFrame, model: model, turn: lesson.turn)
            panel.orderFrontRegardless()
            illustration = panel
            return
        }
        let board = ExplanationOverlay(frame: lesson, displaySize: display.size, card: card, anchor: anchor,
                                       color: model.preferences.cursorColor.tint, subtitles: model.preferences.showSubtitles)
        let panel = PassthroughPanel(frame: display, level: NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2),
                                     content: board)
        panel.orderFrontRegardless()
        canvases.append(panel)
    }

    private func removeDrawing(keeping turn: UUID? = nil) {
        if let panel = illustration, panel.turn != turn {
            panel.orderOut(nil)
            panel.contentView = nil
            illustration = nil
        }
        for panel in canvases { panel.orderOut(nil) }
        canvases.removeAll()
        drawingID = nil
        flight = nil
    }
}

private extension CGFloat {
    var clamped: CGFloat { Swift.max(-1, Swift.min(1, self)) }
}
