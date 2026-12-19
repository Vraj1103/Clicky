import Foundation

/// An inert, bounded storyboard. Narration comes from visible answer lines, never
/// from hidden metadata. Only the app decides where the card sits and how it animates.
public struct Explanation: Equatable, Encodable, Sendable {
    public struct Step: Equatable, Encodable, Sendable {
        public let title: String
        public let line: String
        public let flow: [String]
        public let focus: Int? // One-based, like the wire format.
        public let marks: [Mark]
        public let visual: Visual?

        /// Silent playback leaves time to read both the caption and the diagram.
        public var dwell: TimeInterval { min(11, max(visual == nil ? 3.5 : 6, Double(line.count) / 14 + 1)) }
    }

    struct Cue: Decodable {
        let title: String
        let flow: [String]?
        let focus: Int?
        let marks: [Mark]?
        let visual: Visual?
    }

    public let steps: [Step]
    /// Present only when the model supplied ordinary prose and the app matched
    /// a local illustration. Never presented as model-authored coordinates.
    public let matchedLocally: Bool?
    public var anchored: Bool { steps.contains { !$0.marks.isEmpty || $0.visual?.photo != nil } }
    public var illustrated: Bool { steps.contains { $0.visual != nil } }

    init?(text: String, cues: [Cue], screens: Set<Int>, matchedLocally: Bool = false) {
        guard (2...5).contains(cues.count), text.utf8.count <= 4096 else { return nil }
        let lines = text.split(whereSeparator: \.isNewline).map { String($0).trimmed }.filter { !$0.isEmpty }
        guard lines.count == cues.count else { return nil }

        func readable(_ label: String, limit: Int) -> Bool {
            !label.isEmpty && label.count <= limit && label.isSingleLine
        }
        // Reject the whole sequence rather than silently shifting narration onto another target.
        var result: [Step] = []
        var remainingMarks = 8
        for (cue, line) in zip(cues, lines) {
            let title = cue.title.trimmed
            let nodes = (cue.flow ?? []).map(\.trimmed)
            let marks = cue.marks ?? []
            guard readable(title, limit: 36), readable(line, limit: matchedLocally ? 180 : 140),
                  !nodes.isEmpty || !marks.isEmpty || cue.visual != nil,
                  nodes.isEmpty || (2...4).contains(nodes.count),
                  nodes.allSatisfy({ readable($0, limit: 18) }),
                  marks.count <= min(3, remainingMarks),
                  marks.allSatisfy({ $0.valid(on: screens) && $0.screen == marks.first?.screen }) else { return nil }
            if let visual = cue.visual {
                guard nodes.isEmpty,
                      visual.valid(on: screens, focus: cue.focus, markedScreen: marks.first?.screen) else { return nil }
            } else if let focus = cue.focus, focus < 1 || focus > nodes.count { return nil }
            remainingMarks -= marks.count
            result.append(Step(title: title, line: line, flow: nodes, focus: cue.focus, marks: marks, visual: cue.visual))
        }
        steps = result
        self.matchedLocally = matchedLocally ? true : nil
    }

    /// Remote TTS returns one audio file without word timestamps. Estimate boundaries
    /// from text lengths, using playback position rather than network or wall time.
    public func stepIndex(at fraction: Double) -> Int {
        guard fraction.isFinite, fraction > 0 else { return 0 }
        let lengths = steps.map { $0.line.count }
        let position = min(fraction, 1) * Double(lengths.reduce(0, +))
        var end = 0
        for (index, length) in lengths.enumerated() {
            end += length
            if position < Double(end) { return index }
        }
        return steps.count - 1
    }
}
