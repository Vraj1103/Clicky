import AppKit
import CuefinCore
import XCTest
@testable import CuefinKit

@MainActor
final class PanelWindowTests: XCTestCase {
    private func first<T: NSView>(_ type: T.Type, in root: NSView) -> T? {
        if let match = root as? T { return match }
        for child in root.subviews {
            if let match = first(type, in: child) { return match }
        }
        return nil
    }

    /// Exercise an actual AppKit panel. No global event injection or Accessibility access.
    func testPanelCanMoveAndResizeDuringAnAnswer() throws {
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let usable = CompanionPanel.usable(screen)
        let suite = "io.github.cuefin.window-test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func makeModel() -> Companion {
            var prefs = Preferences()
            prefs.onboarded = true
            return Companion(preferences: prefs, secrets: MemoryStore(), defaults: defaults)
        }
        let model = makeModel()
        let window = CompanionPanel(model: model)
        defer { window.close() }
        window.present(on: screen, anchorX: usable.midX)
        window.displayIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
        XCTAssertTrue(window.styleMask.contains(.resizable))
        XCTAssertTrue(window.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(window.isMovable)
        XCTAssertFalse(window.isMovableByWindowBackground)
        XCTAssertFalse(window.canBecomeMain)
        XCTAssertEqual(window.sharingType, .none)
        let root = try XCTUnwrap(window.contentView)
        let title = try XCTUnwrap(first(TitleDragView.self, in: root))
        XCTAssertTrue(title.acceptsFirstMouse(for: nil))
        let grip = try XCTUnwrap(first(CornerGripView.self, in: root))
        XCTAssertGreaterThan(grip.bounds.width, 10)
        model.phase = .answering
        model.streaming = "This is a test reply."
        model.compose = "My next question"
        model.pinned = true

        let moved = CGPoint(x: usable.minX + 34, y: window.frame.minY - 20)
        window.setFrameOrigin(moved)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        let start = window.frame
        let down = grip.convert(CGPoint(x: 6, y: 6), to: nil)
        func mouse(_ kind: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        }
        grip.mouseDown(with: try mouse(.leftMouseDown, down))
        let drag = CGPoint(x: down.x + 44, y: down.y + 62)
        grip.mouseDragged(with: try mouse(.leftMouseDragged, drag))
        grip.mouseUp(with: try mouse(.leftMouseUp, drag))
        let custom = window.frame
        XCTAssertEqual(custom.minX, start.minX, accuracy: 1)
        XCTAssertEqual(custom.maxY, start.maxY, accuracy: 1)
        XCTAssertEqual(custom.width, start.width + 44, accuracy: 1)
        XCTAssertEqual(custom.height, start.height - 62, accuracy: 1)
        XCTAssertEqual(model.phase, .answering)
        XCTAssertEqual(model.compose, "My next question")
        XCTAssertTrue(model.pinned)

        window.toggleExpansion()
        XCTAssertTrue(model.expanded)
        XCTAssertGreaterThanOrEqual(window.frame.width, custom.width)
        window.toggleExpansion()
        XCTAssertEqual(window.frame, custom)
        window.orderOut(nil)
        model.phase = .ready
        model.route = .settings
        window.present(on: screen, anchorX: usable.maxX)
        XCTAssertEqual(window.frame, custom)
        window.orderOut(nil)

        let restored = CompanionPanel(model: makeModel())
        defer { restored.close() }
        XCTAssertEqual(restored.savedScreen?.displayID, screen.displayID)
        restored.present(on: screen, anchorX: usable.maxX)
        XCTAssertEqual(restored.frame, custom)
        restored.resetPlacement()
        restored.present(on: screen, anchorX: usable.maxX)
        XCTAssertEqual(restored.frame.size, PanelPlacement.bounded(PanelPlacement.standard, within: usable.size))
    }
}
