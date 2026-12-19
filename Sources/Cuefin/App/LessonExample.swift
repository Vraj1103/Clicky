import AppKit
import CuefinCore

/// These prepared examples work before setup. They have no desktop target:
/// in a Mac sample, NEVER map marks intended for the browser film onto an
/// unrelated app. The only picture is a still bundled with the example.
enum LessonExample: String, CaseIterable {
    case flight, geometry, water, orbit, circuit

    var title: String {
        switch self {
        case .flight: return "How a 747 carries a shuttle"
        case .geometry: return "The Pythagorean theorem"
        case .water: return "Inside a water molecule"
        case .orbit: return "Why planets orbit"
        case .circuit: return "A simple circuit"
        }
    }

    func story() -> Explanation? {
        guard let url = IllustrationAssets.url("examples", type: "json"),
              let data = try? Data(contentsOf: url),
              let examples = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]],
              let steps = examples[rawValue]?["steps"] as? [[String: Any]] else { return nil }
        let narration = steps.compactMap { $0["line"] as? String }.joined(separator: "\n")
        let cues = steps.map { $0.filter { $0.key != "marks" && $0.key != "line" } }
        guard let payload = try? JSONSerialization.data(withJSONObject: ["steps": cues]) else { return nil }
        let text = narration + "<cue>" + String(decoding: payload, as: UTF8.self) + "</cue>"
        return try? Guidance.parse(text, screens: self == .flight ? [1] : [], mode: .explain).explanation
    }
}

extension Companion {
    func showExample(_ example: LessonExample) {
        guard !paused, !isBusy, review == nil, let lesson = example.story() else { return }
        clearDrawing()
        floatingSuggestions = nil
        if example == .flight, let url = IllustrationAssets.url("endeavour", type: "jpg"),
           let jpeg = try? Data(contentsOf: url) {
            preparePhotos(for: lesson, images: [ScreenImage(index: 1, jpeg: jpeg)])
        }
        let frame = LessonFrame(turn: UUID(), explanation: lesson, index: 0, screenRevision: screenRevision,
                                displayID: NSScreen.underPointer?.displayID, example: true)
        drawing = Drawing(marks: [], areas: [], lesson: frame)
        playSilently()
    }
}
