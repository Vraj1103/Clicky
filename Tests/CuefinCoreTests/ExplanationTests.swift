import XCTest
@testable import CuefinCore

final class ExplanationTests: XCTestCase {
    private let first = #"{"title":"Lookup","flow":["App","Cache"],"focus":1}"#
    private let second = #"{"title":"Hit","flow":["App","Cache"],"focus":2}"#
    private let point = #"{"type":"point","screen":2,"x":100,"y":200}"#

    private func parse(_ cues: [String], screens: Set<Int> = [], text: String = "Ask.\nRead.") throws -> Reply {
        try Guidance.parse(text + "<cue>{\"steps\":[" + cues.joined(separator: ",") + "]}</cue>",
                           screens: screens, mode: .explain)
    }

    func testNoScreenFlowTimingAndPersistence() throws {
        let reply = try parse([first, second], text: "Ask.\n\nRead it.")
        let story = try XCTUnwrap(reply.explanation)
        XCTAssertEqual(story.steps.map(\.line), ["Ask.", "Read it."])
        XCTAssertEqual(story.steps.map(\.focus), [1, 2])
        XCTAssertEqual(story.steps[0].flow, ["App", "Cache"])
        XCTAssertTrue(reply.marks.isEmpty)
        XCTAssertNil(reply.proposal)
        XCTAssertEqual(story.stepIndex(at: .nan), 0)
        XCTAssertEqual(story.stepIndex(at: 0.30), 0)
        XCTAssertEqual(story.stepIndex(at: 0.34), 1)
        XCTAssertEqual(story.stepIndex(at: 1), 1)
        XCTAssertEqual(story.steps.first?.dwell, 3.5)
        var conversation = Conversation(destination: "test")
        conversation.append("How?", reply: reply)
        let saved = try JSONEncoder().encode(conversation)
        XCTAssertFalse(String(decoding: saved, as: UTF8.self).contains("Lookup"))
        let restored = try JSONDecoder().decode(Conversation.self, from: saved)
        XCTAssertEqual(restored.history(for: "test").first?.answer, reply.text)
        let next = ModelInput(question: "Why?", history: restored.turns)
        let request = try ProviderRequest.make(configuration: Provider.ollama.defaults, key: "", input: next)
        XCTAssertFalse(String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self).contains("Lookup"))
    }

    func testGroundedMarksRequireCapturedScreenAndOneDisplayPerStep() throws {
        let located = #"{"title":"Primary","marks":[\#(point)]}"#
        let story = try XCTUnwrap(parse([located, second], screens: [2]).explanation)
        XCTAssertEqual(story.steps[0].marks.first?.target, CGPoint(x: 100, y: 200))
        XCTAssertNil(try parse([located, second]).explanation)
        XCTAssertNil(try parse([located, second], screens: [1]).explanation)
        XCTAssertNil(try parse([located.replacingOccurrences(of: ":100", with: ":1001"), second], screens: [2]).explanation)
        let mixed = #"{"title":"Both","marks":[\#(point),{"type":"point","screen":1,"x":0,"y":0}]}"#
        XCTAssertNil(try parse([mixed, second], screens: [1,2]).explanation)
        let three = #"{"title":"Bounded","marks":[\#(point),\#(point),\#(point)]}"#
        XCTAssertNil(try parse([three, three, three], screens: [2], text: "One\nTwo\nThree").explanation)
    }

    func testRejectMisalignedOrUnsafeSequenceAsAUnit() throws {
        let bad = [
            #"{"title":"No board"}"#,
            #"{"title":"Invisible\nline","flow":["A","B"]}"#,
            #"{"title":"Ignore\u202E","flow":["A","B"]}"#,
            #"{"title":"Too many","flow":["A","B","C","D","E"]}"#,
            #"{"title":"Too long","flow":["1234567890123456789","B"]}"#,
            #"{"title":"Focus","flow":["A","B"],"focus":3}"#,
            #"{"title":"Empty","flow":[" ","B"]}"#,
            #"{"title":"Empty","marks":[]}"#,
            #"{"title":"Invalid","marks":[{"type":"shell"}]}"#
        ]
        for cue in bad {
            let result = try parse([first, cue])
            XCTAssertNil(result.explanation, cue)
            XCTAssertEqual(result.text, "Ask.\nRead.")
        }
        XCTAssertNil(try parse([first, second], text: "One single line.").explanation)
        XCTAssertNil(try parse([first, second], text: String(repeating: "!", count: 141) + "\nEnd").explanation)
        XCTAssertNil(try parse(Array(repeating: first, count: 6), text: "a\nb\nc\nd\ne\nf").explanation)
    }

    func testSeparateModePreservesGuideAndAgent() throws {
        let text = "Ask.\nRead."
        let prefix = text + #"<cue>{"steps":[\#(first),\#(second)]"#
        let raw = prefix + "}</cue>"
        let action = prefix + #","action":{"type":"key","screen":1,"key":"tab"}}</cue>"#
        XCTAssertNil(try Guidance.parse(raw, screens: [1], mode: .guide).explanation)
        let agent = try Guidance.parse(action, screens: [1], mode: .agent)
        XCTAssertNil(agent.explanation)
        XCTAssertEqual(agent.proposal?.key, .tab)
        let explained = try Guidance.parse(action, screens: [1], mode: .explain)
        XCTAssertNil(explained.explanation)
        XCTAssertNil(explained.proposal)
        for index in text.count...raw.count {
            XCTAssertEqual(Guidance.visibleText(String(raw.prefix(index))), text)
        }
        XCTAssertTrue(ModelInput(question: "How?", mode: .explain).systemPrompt.contains("Visual explanation mode"))
        XCTAssertFalse(ModelInput(question: "How?", mode: .guide).systemPrompt.contains("Visual explanation mode"))
    }

    func testCardAvoidsTargetAndPanelWithinVisibleBounds() {
        let bounds = CGRect(x: 22, y: 40, width: 1400, height: 820)
        let size = CGSize(width: 438, height: 235)
        let panel = CGRect(x: 900, y: 100, width: 500, height: 700)
        let target = CGRect(x: 100, y: 310, width: 120, height: 140)
        let card = ExplanationPlacement.card(in: bounds, size: size, avoiding: [panel, target])
        XCTAssertTrue(bounds.contains(card))
        XCTAssertFalse(card.intersects(panel))
        XCTAssertFalse(card.intersects(target))
        let small = CGRect(x: 25, y: 25, width: 400, height: 200)
        XCTAssertEqual(ExplanationPlacement.card(in: small, size: size, avoiding: [small]), small)
    }
}
