import Foundation
import XCTest
@testable import CuefinCore

final class VisualTests: XCTestCase {
    private let model = #"{"shape":"cylinder","at":[-10,20,0],"size":[18,80,18],"angles":[0,0,30],"spin":true,"label":"Rotor"}"#
    private let sketch = #"{"type":"arrow","p":[100,350,500,120,900,350],"motion":"flow","label":"Air","color":"teal"}"#
    private let photo = #"{"screen":2,"x":100,"y":200,"x2":800,"y2":900}"#

    private func reply(_ visual: String, extra: String = "", screens: Set<Int> = []) throws -> Reply {
        let data = #"{"steps":[{"title":"Look","visual":\#(visual)\#(extra)},{"title":"Trace","visual":{"scene":"lift"},"focus":2}]}"#
        return try Guidance.parse("Air splits.\nIt turns.<cue>\(data)</cue>", screens: screens, mode: .explain)
    }

    func testScenePaletteAndFocus() throws {
        for scene in Visual.Scene.allCases {
            let input = #"{"scene":"\#(scene.rawValue)"}"#
            let focus = #","focus":\#(scene.parts.count)"#
            let result = try XCTUnwrap(reply(input, extra: focus).explanation)
            XCTAssertEqual(result.steps[0].visual?.parts, scene.parts)
            XCTAssertTrue(result.illustrated)
            XCTAssertFalse(result.anchored)
            XCTAssertEqual(result.steps[0].dwell, 6)
            XCTAssertNil(try reply(input, extra: #","focus":0"#).explanation)
            XCTAssertNil(try reply(input, extra: #","focus":\#(scene.parts.count+1)"#).explanation)
        }
    }

    func testEveryBrowserStoryMatchesTheMacDrawingProtocol() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Sources/Cuefin/Illustrations/examples.json"))
        let topics = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
        XCTAssertEqual(topics.count, 5)
        var scenes = Set<Visual.Scene>()
        for (name, topic) in topics {
            let steps = try XCTUnwrap(topic["steps"] as? [[String: Any]])
            let lines = steps.compactMap { $0["line"] as? String }.joined(separator: "\n")
            let payload = try JSONSerialization.data(withJSONObject: ["steps": steps])
            let raw = lines + "<cue>" + String(decoding: payload, as: UTF8.self) + "</cue>"
            let reply = try Guidance.parse(raw, screens: name == "flight" ? [1] : [], mode: .explain)
            let explanation = try XCTUnwrap(reply.explanation, name)
            XCTAssertNil(explanation.matchedLocally, name)
            XCTAssertEqual(explanation.steps.count, steps.count)
            XCTAssertEqual(explanation.anchored, name == "flight")
            XCTAssertTrue(explanation.illustrated)
            scenes.formUnion(explanation.steps.compactMap(\.visual?.scene))
        }
        XCTAssertEqual(scenes, Set(Visual.Scene.allCases))
    }

    func testRealTinyModelProseRecoveryNeverUsesInvalidGeometry() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("docs/evidence/visual-replies.json"))
        let samples = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertEqual(samples.count, 2)
        for (i, sample) in samples.enumerated() {
            let raw = try XCTUnwrap(sample["raw"] as? String)
            let reply = try Guidance.parse(raw, screens: i == 0 ? [1] : [], mode: .explain)
            let plan = try XCTUnwrap(reply.explanation)
            XCTAssertTrue(plan.matchedLocally == true)
            XCTAssertFalse(plan.anchored)
            XCTAssertEqual(reply.text.split(whereSeparator: \.isWhitespace),
                           plan.steps.flatMap { $0.line.split(whereSeparator: \.isWhitespace) })
            XCTAssertNil(reply.proposal)
            XCTAssertTrue(reply.marks.isEmpty)
            XCTAssertTrue(plan.steps.allSatisfy { $0.visual?.model == nil && $0.marks.isEmpty })
            if i == 0 {
                XCTAssertEqual(plan.steps.map(\.focus), [2, 1, 3, 5])
                XCTAssertEqual(plan.steps.compactMap(\.visual?.scene), [.carrier, .carrier, .lift, .carrier])
            } else {
                XCTAssertEqual(plan.steps.count, 4)
                XCTAssertTrue(plan.steps.last?.line.contains("104.5") == true)
                XCTAssertTrue(plan.steps.allSatisfy { $0.visual?.scene == .water })
            }
            XCTAssertNil(try Guidance.parse(raw, screens: [], mode: .guide).explanation)
        }
        for text in ["The water is deep. The sun is out.", "Each wing of the hotel has a lift. It can carry a shuttle.",
                     "Drink water. It's good for you.", "The 747 carries the shuttle."] {
            XCTAssertNil(try Guidance.parse(text, screens: [], mode: .explain).explanation)
        }
    }

    func testValidSketchModelAndEncodings() throws {
        let custom = try XCTUnwrap(reply(#"{"model":[\#(model)]}"#).explanation)
        let part = try XCTUnwrap(custom.steps.first?.visual)
        XCTAssertTrue(part.rotates)
        XCTAssertEqual(part.parts, ["Rotor"])
        XCTAssertEqual(part.model?.first?.angles, [0, 0, 30])
        let drawn = try XCTUnwrap(reply(#"{"sketch":[\#(sketch)]}"#).explanation)
        let visual = try XCTUnwrap(drawn.steps.first?.visual)
        XCTAssertEqual(visual.sketch?.first?.motion, .flow)
        XCTAssertFalse(visual.rotates)
        XCTAssertEqual(try JSONDecoder().decode(Visual.self, from: JSONEncoder().encode(visual)), visual)
        // Unknown executable-looking keys never round-trip to a drawing client.
        let reply = try reply(#"{"scene":"carrier","src":"https://example.com","html":"<script>"}"#)
        let encoded = String(decoding: try JSONEncoder().encode(reply.explanation), as: UTF8.self)
        XCTAssertFalse(encoded.contains("https"))
        XCTAssertFalse(encoded.contains("script"))
        XCTAssertNil(reply.proposal)
    }

    func testPhotoIsBoundToSharedFrameAndPixelCoordinates() throws {
        let detail = #"{"photo":\#(photo)}"#
        let result = try XCTUnwrap(reply(detail, screens: [2]).explanation)
        XCTAssertTrue(result.anchored)
        let crop = try XCTUnwrap(result.steps[0].visual?.photo)
        XCTAssertEqual(crop.crop(in: CGSize(width: 2000, height: 500)), CGRect(x: 200, y: 100, width: 1400, height: 350))
        XCTAssertNil(try reply(detail).explanation)
        XCTAssertNil(try reply(detail, screens: [1]).explanation)
        XCTAssertNil(try reply(detail, extra: #","focus":1"#, screens: [2]).explanation)
        let mixed = #","marks":[{"type":"point","x":100,"y":0,"screen":1}]"#
        XCTAssertNil(try reply(detail, extra: mixed, screens: [1,2]).explanation)
        for bad in ["-200","100","115","1001"] {
            XCTAssertNil(try reply(detail.replacingOccurrences(of: "800", with: bad), screens: [2]).explanation)
        }
    }

    func testRejectUnboundedOrAmbiguousInputPreservingVisibleLines() throws {
        let inputs = [
            "{}", #"{"scene":"external"}"#,
            #"{"scene":"carrier","sketch":[\#(sketch)]}"#,
            #"{"model":[\#(Array(repeating: model, count: 19).joined(separator: ","))]}"#,
            #"{"sketch":[\#(Array(repeating: sketch, count: 21).joined(separator: ","))]}"#,
            #"{"sketch":[{"type":"arrow","p":[0,0,0,0]}]}"#,
            #"{"sketch":[{"type":"dot","p":[500,501]}]}"#,
            #"{"sketch":[{"type":"text","p":[500,120]}]}"#,
            #"{"sketch":[{"type":"box","p":[50,100,800,200],"motion":"flow"}]}"#,
            #"{"sketch":[{"type":"line","p":[0,0,80]}]}"#,
            #"{"sketch":[{"type":"polygon","p":[0,0,80,70]}]}"#,
            #"{"model":[\#(model.replacingOccurrences(of: "Rotor", with: "a\u{202e}b"))]}"#,
            #"{"model":[\#(model.replacingOccurrences(of: "18,80", with: "0,80"))]}"#,
            #"{"model":[\#(model.replacingOccurrences(of: "0,0,30", with: "720"))]}"#,
            #"{"model":[\#(model.replacingOccurrences(of: "20,0", with: "101,0"))]}"#
        ]
        for input in inputs {
            let result = try reply(input)
            XCTAssertEqual(result.text, "Air splits.\nIt turns.")
            XCTAssertNil(result.explanation, input)
            XCTAssertNil(result.proposal)
        }
        XCTAssertNil(try reply(#"{"scene":"water"}"#, extra: #","flow":["A","B"]"#).explanation)
    }

    func testMultisegmentInkIsBounded() throws {
        let extra = #","marks":[{"type":"line","screen":1,"x":200,"y":200,"x2":200,"y2":200,"via":[100,350,300,350],"color":"amber"}]"#
        let scene = #"{"scene":"pythagoras"}"#
        let result = try XCTUnwrap(reply(scene, extra: extra, screens: [1]).explanation)
        XCTAssertEqual(result.steps.first?.marks.first?.via, [100,350,300,350])
        XCTAssertEqual(result.steps.first?.marks.first?.color, .amber)
        for invalid in ["", "50", "1,1001", Array(repeating: "0", count: 26).joined(separator: ",")] {
            XCTAssertNil(try reply(scene, extra: extra.replacingOccurrences(of: "100,350,300,350", with: invalid),
                                   screens: [1]).explanation)
        }
        XCTAssertNil(try reply(scene, extra: extra.replacingOccurrences(of: "line", with: "point"), screens: [1]).explanation)
    }
}
