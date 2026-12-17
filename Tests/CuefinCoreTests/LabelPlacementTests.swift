import Foundation
import XCTest
@testable import CuefinCore

final class LabelPlacementTests: XCTestCase {
    func testCrowdedToolbarAndUnlabelledTargets() throws {
        let bounds = CGRect(x: 10, y: 35, width: 600, height: 400)
        let targets = [490, 532, 575].map { CGRect(x: $0, y: 39, width: 34, height: 34) }
        let labels = LabelPlacement.frames(in: bounds, targets: targets, sizes: [
            CGSize(width: 160, height: 46), nil, CGSize(width: 136, height: 30)
        ])
        let a = try XCTUnwrap(labels[0]), b = try XCTUnwrap(labels[2])
        XCTAssertNil(labels[1])
        XCTAssertFalse(a.intersects(b))
        for frame in [a, b] {
            XCTAssertTrue(bounds.contains(frame))
            XCTAssertFalse(targets.contains(where: frame.intersects))
        }
    }

    func testOverlappingPointsUseDistinctLabels() {
        let bounds = CGRect(x: 0, y: 0, width: 720, height: 450)
        let rect = CGRect(x: 280, y: 180, width: 42, height: 42)
        let frames = LabelPlacement.frames(in: bounds, targets: Array(repeating: rect, count: 3),
            sizes: Array(repeating: CGSize(width: 120, height: 32), count: 3)).compactMap { $0 }
        XCTAssertEqual(frames.count, 3)
        XCTAssertEqual(frames.first?.midX, rect.midX)
        for (i, frame) in frames.enumerated() {
            XCTAssertFalse(rect.intersects(frame))
            XCTAssertFalse(frames.prefix(i).contains(where: frame.intersects))
        }
    }

    func testTinyBoundsPreferClampedLabelToOffscreenText() {
        let small = CGRect(x: 14, y: 74, width: 40, height: 23)
        XCTAssertEqual(LabelPlacement.frames(in: small, targets: [small], sizes: [
            CGSize(width: 212, height: 50)
        ]), [small])
    }
}
