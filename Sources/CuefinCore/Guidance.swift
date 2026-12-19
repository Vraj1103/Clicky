#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

public enum InteractionMode: String, CaseIterable, Codable, Sendable {
    case guide, explain, agent
}

public struct Mark: Equatable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case point, ring, box, arrow, line, note
    }
    public let type: Kind
    public let screen: Int
    public var x: Double
    public var y: Double
    public let x2: Double?
    public let y2: Double?
    public let label: String?
    public let via: [Double]?
    public let color: Visual.Ink?

    public var start: CGPoint { CGPoint(x: x, y: y) }
    public var end: CGPoint { CGPoint(x: x2 ?? x, y: y2 ?? y) }
    public var target: CGPoint {
        switch type {
        case .arrow: return end
        case .box, .ring: return CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        default: return start
        }
    }

    public init(type: Kind, screen: Int, x: Double, y: Double, x2: Double? = nil, y2: Double? = nil,
                label: String? = nil, via: [Double]? = nil, color: Visual.Ink? = nil) {
        self.type = type
        self.screen = screen
        self.x = x
        self.y = y
        self.x2 = x2
        self.y2 = y2
        self.label = label
        self.via = via
        self.color = color
    }

    func valid(on screens: Set<Int>) -> Bool {
        if let via {
            guard type == .line || type == .arrow, (2...24).contains(via.count), via.count.isMultiple(of: 2),
                  via.allSatisfy({ (0...1000).contains($0) }) else { return false }
        }
        guard screens.contains(screen), [x, y, x2 ?? x, y2 ?? y].allSatisfy({ (0...1000).contains($0) }),
              label.map({ $0.count <= 48 && $0.isSingleLine }) ?? true else { return false }
        switch type {
        case .point: return true
        case .note: return !(label?.trimmed.isEmpty ?? true)
        case .line, .arrow: return x2 != nil && y2 != nil && (start != end || via != nil)
        case .ring, .box: return x2 != nil && y2 != nil && x2 != x && y2 != y
        }
    }
}

/// Describes a proposal. No model response grants permission to execute it.
public struct Proposal: Equatable, Decodable, Sendable {
    public enum Kind: String, Decodable, Sendable { case click, type, scroll, key }
    public enum Key: String, Decodable, Sendable { case tab, escape, left, right, up, down }
    public enum Direction: String, Decodable, Sendable { case up, down }
    public let type: Kind
    public let screen: Int
    public let x: Double?
    public let y: Double?
    public let text: String?
    public let direction: Direction?
    public let key: Key?

    public var location: CGPoint? {
        guard let x, let y else { return nil }
        return CGPoint(x: x, y: y)
    }

    public var title: String {
        switch type {
        case .click: return "Click the highlighted spot"
        case .type: return "Insert text at the selection"
        case .scroll: return "Scroll \(direction?.rawValue ?? "")"
        case .key: return "Press \(key?.rawValue.capitalized ?? "")"
        }
    }

    func valid(on screens: Set<Int>) -> Bool {
        guard screens.contains(screen) else { return false }
        switch type {
        case .click, .scroll:
            guard let x, let y, (0..<1000).contains(x), (0..<1000).contains(y),
                  text == nil, key == nil else { return false }
            return (type == .scroll) == (direction != nil)
        case .type:
            guard let text, !text.trimmed.isEmpty, text.count <= 1000, text.isSingleLine,
                  x == nil, y == nil, key == nil, direction == nil else { return false }
            return true
        case .key:
            return key != nil && x == nil && y == nil && text == nil && direction == nil
        }
    }
}

extension String {
    var isSingleLine: Bool {
        !unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) ||
            CharacterSet.newlines.contains($0) || (0x202A...0x202E).contains($0.value) ||
            (0x2066...0x2069).contains($0.value) })
    }
}

public struct Reply: Equatable, Sendable {
    public let text: String
    public var marks: [Mark]
    public let suggestions: [String]
    public let proposal: Proposal?
    public let explanation: Explanation?

    public init(text: String, marks: [Mark] = [], suggestions: [String] = [], proposal: Proposal? = nil,
                explanation: Explanation? = nil) {
        self.text = text
        self.marks = marks
        self.suggestions = suggestions
        self.proposal = proposal
        self.explanation = explanation
    }
}

public enum Guidance {
    static let opening = "<cue>"
    static let closing = "</cue>"

    /// Keep incomplete metadata out of captions, speech, and model history even across token boundaries.
    public static func visibleText(_ raw: String, final: Bool = false) -> String {
        if let tag = raw.range(of: opening, options: .caseInsensitive) {
            return String(raw[..<tag.lowerBound]).trimmed
        }
        if !final {
            for size in (1..<opening.count).reversed() where raw.suffix(size).lowercased() == opening.prefix(size) {
                return String(raw.dropLast(size)).trimmed
            }
        }
        return raw.trimmed
    }

    public static func parse(_ raw: String, screens: Set<Int>, mode: InteractionMode) throws -> Reply {
        let text = visibleText(raw, final: true)
        guard !text.isEmpty else { throw CuefinError.emptyResponse }
        // An invalid story is never partially replayed. A small local matcher
        // can use just the visible sentences, with no access to failed geometry.
        func plain() -> Reply {
            let fallback = mode == .explain ? Explanation.matchingProse(text) : nil
            return Reply(text: text, explanation: fallback)
        }
        guard let tag = raw.range(of: opening, options: .caseInsensitive),
              let end = raw.range(of: closing, options: .caseInsensitive, range: tag.upperBound..<raw.endIndex),
              raw[end.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let data = raw[tag.upperBound..<end.lowerBound].data(using: .utf8), data.count <= 16384,
              let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return plain() }

        let decoder = JSONDecoder()
        func decode<T: Decodable>(_ item: Any, as: T.Type) -> T? {
            guard JSONSerialization.isValidJSONObject(item),
                  let data = try? JSONSerialization.data(withJSONObject: item) else { return nil }
            return try? decoder.decode(T.self, from: data)
        }
        let marks = (body["marks"] as? [Any] ?? []).compactMap { decode($0, as: Mark.self) }
            .filter { $0.valid(on: screens) }.prefix(8)
        let suggestions = (body["next"] as? [String] ?? []).map(\.trimmed)
            .filter { !$0.isEmpty && $0.isSingleLine && $0.count <= 80 }.prefix(3)
        if mode == .explain, body["action"] == nil, let steps = body["steps"],
           let cues = decode(steps, as: [Explanation.Cue].self),
           let explanation = Explanation(text: text, cues: cues, screens: screens) {
            return Reply(text: text, suggestions: Array(suggestions), explanation: explanation)
        }
        if mode == .explain, body["action"] == nil, marks.isEmpty,
           let fallback = Explanation.matchingProse(text) {
            return Reply(text: text, suggestions: Array(suggestions), explanation: fallback)
        }
        var proposal: Proposal?
        if mode == .agent, let action = body["action"],
           let candidate = decode(action, as: Proposal.self), candidate.valid(on: screens) {
            proposal = candidate
        }
        return Reply(text: text, marks: Array(marks), suggestions: Array(suggestions), proposal: proposal)
    }
}
