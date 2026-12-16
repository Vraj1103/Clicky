import Foundation
import XCTest
@testable import CuefinCore

final class PanelPlacementTests: XCTestCase {
    private let primary = CGRect(x: 0, y: 28, width: 1440, height: 850)
    private let other = CGRect(x: -1680, y: -80, width: 1680, height: 1000)

    func testSaveAndRestoreAcrossRearrangedDisplays() throws {
        let frame = CGRect(x: -1430, y: 105, width: 530, height: 532)
        let saved = PanelPlacement(frame: frame, display: 17, usable: other)
        let restored = try JSONDecoder().decode(PanelPlacement.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(restored.display, 17)
        XCTAssertEqual(restored.frame(in: other), frame)
        let shifted = restored.frame(in: primary)
        XCTAssertEqual(shifted.minX, primary.minX + 250)
        XCTAssertEqual(shifted.maxY, primary.maxY - (other.maxY - frame.maxY))
        XCTAssertEqual(shifted.size, frame.size)
    }

    func testSmallDisplayAndOffScreenOriginsStayReachable() {
        let old = CGRect(x: -2000, y: -1600, width: 1600, height: 1000)
        let placement = PanelPlacement(frame: old, display: 2, usable: other)
        for screen in [primary, CGRect(x: -270, y: 45, width: 270, height: 315)] {
            XCTAssertEqual(placement.frame(in: screen), screen)
            XCTAssertEqual(placement.frame(in: screen, expanded: true), screen)
        }
    }

    func testExpandingThenCollapsingRestoresCustomSizeAndOrigin() {
        let rect = CGRect(x: 950, y: 95, width: 466, height: 510)
        let saved = PanelPlacement(frame: rect, display: 3, usable: primary)
        XCTAssertEqual(saved.frame(in: primary, expanded: true).size, PanelPlacement.large)
        XCTAssertTrue(primary.contains(saved.frame(in: primary, expanded: true)))
        XCTAssertEqual(saved.frame(in: primary), rect)
    }

    func testDragAcrossBothAxesKeepsTopLeftFixedAndRespectsBounds() {
        let start = CGRect(x: 280, y: 200, width: 420, height: 530)
        let normal = PanelPlacement.resized(from: start, delta: CGPoint(x: 47, y: -73), in: primary)
        XCTAssertEqual(normal, CGRect(x: 280, y: 127, width: 467, height: 603))
        let tiny = PanelPlacement.resized(from: start, delta: CGPoint(x: -900, y: 900), in: primary)
        XCTAssertEqual(tiny.size, PanelPlacement.minimum)
        let large = PanelPlacement.resized(from: start, delta: CGPoint(x: 2000, y: -2000), in: primary)
        XCTAssertEqual(large.minX, start.minX)
        XCTAssertEqual(large.maxY, start.maxY)
        XCTAssertEqual(large.maxX, primary.maxX)
        XCTAssertEqual(large.minY, primary.minY)
    }

    func testDefaultPlacementAvoidsTargetUntilPositionedByUser() {
        let point = CGPoint(x: primary.maxX - 80, y: primary.maxY - 200)
        let normal = PanelPlacement.initial(in: primary, anchorX: primary.maxX)
        XCTAssertEqual(normal.size, PanelPlacement.standard)
        XCTAssertTrue(normal.contains(point))
        XCTAssertFalse(PanelPlacement.initial(in: primary, anchorX: primary.maxX, avoiding: point).contains(point))
        let low = CGPoint(x: point.x, y: primary.minY + 10)
        XCTAssertEqual(PanelPlacement.initial(in: primary, anchorX: primary.maxX, avoiding: low), normal)
    }
}
