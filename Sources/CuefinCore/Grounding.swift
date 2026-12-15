import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

public struct TextAnchor: Sendable {
    public let text: String
    public let position: CGPoint

    public init(text: String, position: CGPoint) {
        self.text = text
        self.position = position
    }
}

public extension Mark {
    /// Local OCR can improve a guide point. Do not use this to modify approved actions.
    func aligned(to anchors: [TextAnchor]) -> Self {
        guard type == .point, let label = label?.trimmed.lowercased(), !label.isEmpty else { return self }
        let matches = anchors.compactMap { anchor -> (CGPoint, CGFloat)? in
            guard anchor.text.trimmed.lowercased() == label,
                  (0...1000).contains(anchor.position.x), (0...1000).contains(anchor.position.y) else { return nil }
            return (anchor.position, hypot(anchor.position.x - start.x, anchor.position.y - start.y))
        }.sorted { $0.1 < $1.1 }
        guard let best = matches.first, best.1 <= 120 else { return self }
        if matches.count > 1, matches[1].1 - best.1 < 20 { return self }
        var adjusted = self
        adjusted.x = best.0.x
        adjusted.y = best.0.y
        return adjusted
    }
}

/// A small, transient grayscale grid for detecting stale action proposals. Rows start at the top.
public struct SceneSample: Sendable {
    public static let columns = 96
    public static let rows = 64
    private let values: [UInt8]

    public init?(_ values: [UInt8]) {
        guard values.count == Self.columns * Self.rows else { return nil }
        self.values = values
    }

    public func resembles(_ newer: SceneSample, near point: CGPoint?) -> Bool {
        var changed = 0
        var localDelta = 0
        let center = point.map {
            (Int(max(0, min(999, $0.x)) * CGFloat(Self.columns) / 1000),
             Int(max(0, min(999, $0.y)) * CGFloat(Self.rows) / 1000))
        }
        for (index, old) in values.enumerated() {
            let diff = abs(Int(old) - Int(newer.values[index]))
            if diff > 18 { changed += 1 }
            if let center,
               abs(index % Self.columns - center.0) <= 1 && abs(index / Self.columns - center.1) <= 1 {
                localDelta += diff
            }
        }
        return changed < values.count / 40 && localDelta < 72
    }
}
