#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import CuefinCore

final class GuidanceTests: XCTestCase {
    func testMarkerNeverAppearsInStreamingSpeech() throws {
        let answer = "Use Share. "
        let suffix = #"<cue>{"marks":[{"type":"point","screen":2,"x":96,"y":556,"label":"Share"}],"next":["And then?"]}</cue>"#
        for index in 0...suffix.count {
            XCTAssertEqual(Guidance.visibleText(answer + suffix.prefix(index)), "Use Share.")
        }
        let reply = try Guidance.parse(answer + suffix, screens: [1, 2], mode: .guide)
        XCTAssertEqual(reply.text, "Use Share.")
        XCTAssertEqual(reply.marks.first?.target, CGPoint(x: 96, y: 556))
        XCTAssertEqual(reply.suggestions, ["And then?"])
        XCTAssertTrue(try Guidance.parse(answer + suffix, screens: [1], mode: .guide).marks.isEmpty)
        XCTAssertEqual(Guidance.visibleText("a < b", final: true), "a < b")
    }

    func testInvalidAndExtraneousInstructionsDoNothing() throws {
        let malformed = [
            "Help<cue>not json</cue>", "Help<cue>{", "Help<cue>[]</cue>",
            "Help<cue>{\"action\":{\"type\":\"key\",\"screen\":1,\"key\":\"tab\"}}</cue> unexpected",
            "Help<cue>{\"action\":{\"type\":\"type\",\"screen\":1,\"text\":\"no\\nenter\"}}</cue>",
            "Help<cue>{\"action\":{\"type\":\"key\",\"screen\":1,\"key\":\"return\"}}</cue>",
            "Help<cue>{\"action\":{\"type\":\"click\",\"screen\":1,\"x\":1000,\"y\":20}}</cue>",
            "Help<cue>{\"action\":{\"type\":\"shell\",\"text\":\"ls\"}}</cue>"
        ]
        for raw in malformed {
            let reply = try Guidance.parse(raw, screens: [1], mode: .agent)
            XCTAssertNil(reply.proposal, raw)
            XCTAssertEqual(reply.text, "Help")
        }
        XCTAssertThrowsError(try Guidance.parse("<cue>{}</cue>", screens: [], mode: .guide))
    }

    func testAProposalNeedsAgentModeAndAnActualScreen() throws {
        let raw = #"Click<cue>{"action":{"type":"click","screen":2,"x":120,"y":488}}</cue>"#
        XCTAssertNil(try Guidance.parse(raw, screens: [1, 2], mode: .guide).proposal)
        XCTAssertNil(try Guidance.parse(raw, screens: [1], mode: .agent).proposal)
        let proposal = try Guidance.parse(raw, screens: [2], mode: .agent).proposal
        XCTAssertEqual(proposal?.location, CGPoint(x: 120, y: 488))
        let type = #"Insert<cue>{"action":{"type":"type","screen":1,"text":"Welcome!"}}</cue>"#
        XCTAssertEqual(try Guidance.parse(type, screens: [1], mode: .agent).proposal?.text, "Welcome!")
    }

    func testOneBadDrawingDoesNotDropTheOthers() throws {
        let raw = """
        Try this.
        <cue>{"marks":[{"type":"arrow","screen":1,"x":0,"y":5,"x2":340,"y2":88},
        {"type":"box","screen":1,"x":123,"y":200,"x2":423,"y2":400},
        {"type":"ring","screen":2,"x":320,"y":220},
        {"type":"point","screen":1,"x":-20,"y":0},null],
        "next":["Try again","  ","What else?","Show a shortcut","Another"]}</cue>
        """
        let reply = try Guidance.parse(raw, screens: [1, 2], mode: .guide)
        XCTAssertEqual(reply.marks.map(\.type), [.arrow, .box])
        XCTAssertEqual(reply.marks.map(\.target), [.init(x: 340, y: 88), .init(x: 273, y: 300)])
        XCTAssertEqual(reply.suggestions.count, 3)
    }

    func testCoordinateSpacesAndRetinaCrop() {
        let screen = CGRect(x: -1920, y: 640, width: 1920, height: 1080)
        let canvas = Canvas(frame: screen)
        XCTAssertEqual(canvas.desktopPoint(.zero), CGPoint(x: -1920, y: 1720))
        XCTAssertEqual(canvas.desktopPoint(CGPoint(x: 1000, y: 1000)), CGPoint(x: 0, y: 640))
        XCTAssertEqual(canvas.modelPoint(CGPoint(x: -960, y: 1180)), CGPoint(x: 500, y: 500))
        let crop = Canvas(frame: CGRect(x: -1820, y: 660, width: 400, height: 300))
        XCTAssertEqual(crop.sourceRect(in: screen), CGRect(x: 100, y: 760, width: 400, height: 300))
        XCTAssertEqual(crop.desktopRect(CGRect(x: 100, y: 100, width: 250, height: 500)),
                       CGRect(x: -1780, y: 780, width: 100, height: 150))
        XCTAssertEqual(crop.rasterSize(scale: 2), CGSize(width: 800, height: 600))
        XCTAssertEqual(canvas.rasterSize(scale: 2), CGSize(width: 1568, height: 882))
    }
}
