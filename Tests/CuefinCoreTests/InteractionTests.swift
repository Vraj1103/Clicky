import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import CuefinCore

final class InteractionTests: XCTestCase {
    func testPushToTalkDoesNotTriggerOnShortTapsOrRepeat() {
        var gate = HoldGate()
        XCTAssertNil(gate.update(pressed: true, now: 0))
        XCTAssertNil(gate.update(pressed: false, now: 0.1))
        XCTAssertNil(gate.update(pressed: true, now: 1.0))
        XCTAssertEqual(gate.update(pressed: true, now: 1.2), .began)
        XCTAssertNil(gate.update(pressed: true, now: 2))
        XCTAssertEqual(gate.update(pressed: false, now: 3), .ended)
        XCTAssertNil(gate.update(pressed: false, now: 4))
        gate.suppressUntilRelease()
        XCTAssertNil(gate.update(pressed: true, now: 5))
        XCTAssertNil(gate.update(pressed: true, now: 6))
        XCTAssertNil(gate.update(pressed: false, now: 7))
    }

    func testAlignmentNeedsOneUnambiguousNearbyMatch() {
        let point = Mark(type: .point, screen: 1, x: 430, y: 805, label: "Share")
        let nearby = TextAnchor(text: "SHARE", position: CGPoint(x: 441, y: 802))
        let other = TextAnchor(text: "Share", position: CGPoint(x: 440, y: 810))
        let far = TextAnchor(text: "Share", position: CGPoint(x: 100, y: 300))
        XCTAssertEqual(point.aligned(to: [far, nearby]).target, nearby.position)
        XCTAssertEqual(point.aligned(to: [nearby, other]), point)
        XCTAssertEqual(point.aligned(to: [far]), point)
        XCTAssertEqual(point.aligned(to: [.init(text: "Other", position: other.position)]), point)
    }

    func testStaleScreenGuardChecksLocalAndGlobalChanges() throws {
        var pixels = Array(repeating: UInt8(50), count: SceneSample.rows * SceneSample.columns)
        let baseline = try XCTUnwrap(SceneSample(pixels))
        let target = CGPoint(x: 500, y: 500)
        let center = SceneSample.columns * (SceneSample.rows / 2) + SceneSample.columns / 2
        pixels[0] = 255
        XCTAssertTrue(baseline.resembles(try XCTUnwrap(SceneSample(pixels)), near: target))
        pixels[center] = 255
        XCTAssertFalse(baseline.resembles(try XCTUnwrap(SceneSample(pixels)), near: target))
        for index in 0..<500 { pixels[index] = 200 }
        XCTAssertFalse(baseline.resembles(try XCTUnwrap(SceneSample(pixels)), near: nil))
        XCTAssertNil(SceneSample([1]))
    }
}
