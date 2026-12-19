import Foundation

/// A data-only illustration, selected by the model. The app owns the renderer,
/// material palette, timing, placement and interaction. There is no asset URL,
/// code, HTML, path, provider credential or desktop action in this protocol.
public struct Visual: Codable, Equatable, Sendable {
    public enum Ink: String, Codable, Sendable, CaseIterable {
        case blue, teal, amber, rose, purple, slate, green
    }

    public enum Scene: String, Codable, Sendable, CaseIterable {
        case carrier, lift, turbofan, water, pythagoras, orbit

        // Stable IDs for picking. The canvas returns only an integer into this
        // list. No script or model can send a question through this channel.
        public var parts: [String] {
            switch self {
            case .carrier: return ["Shuttle", "747", "Wings", "Engines", "Tail fins"]
            case .lift: return ["Airflow", "Wing", "Lift", "Downwash"]
            case .turbofan: return ["Fan", "Compressor", "Combustor", "Turbine", "Exhaust"]
            case .water: return ["Oxygen", "Hydrogen", "Bonds"]
            case .pythagoras: return ["Right triangle", "a²", "b²", "c²"]
            case .orbit: return ["Sun", "Planet", "Gravity", "Velocity"]
            }
        }

        public var rotates: Bool { [.carrier, .turbofan, .water].contains(self) }

        public var subject: String {
            switch self {
            case .carrier: return "the NASA 747 shuttle carrier"
            case .lift: return "the airflow around a wing"
            case .turbofan: return "a turbofan engine"
            case .water: return "a water molecule"
            case .pythagoras: return "the Pythagorean theorem"
            case .orbit: return "a planetary orbit"
            }
        }
    }

    /// Points in a 1000 × 500, top-left drawing. Paths may have bends. A flow
    /// follows its entire path, which is useful for forces and moving signals.
    public struct Stroke: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable { case line, arrow, box, oval, polygon, dot, text }
        public enum Motion: String, Codable, Sendable { case flow, pulse }
        public let type: Kind
        public let p: [Double]
        public let color: Ink?
        public let label: String?
        public let motion: Motion?

        fileprivate var valid: Bool {
            guard (2...32).contains(p.count), p.count.isMultiple(of: 2),
                  p.enumerated().allSatisfy({ (0...($0.offset.isMultiple(of: 2) ? 1000.0 : 500.0)).contains($0.element) }),
                  label.map(Visual.validName) ?? true else { return false }
            if motion == .flow && type != .line && type != .arrow { return false }
            switch type {
            case .text: return p.count == 2 && label != nil
            case .dot: return p.count == 2
            case .box, .oval: return p.count == 4 && p[0] != p[2] && p[1] != p[3]
            case .line, .arrow, .polygon:
                guard p.count >= (type == .polygon ? 6 : 4) else { return false }
                // Zero-length segments have no direction or animation duration.
                for i in stride(from: 2, to: p.count, by: 2) {
                    if p[i] == p[i - 2] && p[i + 1] == p[i - 1] { return false }
                }
                return true
            }
        }
    }

    /// Three-dimensional parts use a right-handed, y-up coordinate system.
    /// The renderer fits the assembly to the viewport. Cylinder axes are +y.
    public struct Part: Codable, Equatable, Sendable {
        public enum Shape: String, Codable, Sendable { case sphere, box, cylinder, cone, ring }
        public let shape: Shape
        public let at: [Double]
        public let size: [Double]
        public let angles: [Double]?
        public let color: Ink?
        public let label: String
        public let spin: Bool?

        fileprivate var valid: Bool {
            func triple(_ values: [Double], _ range: ClosedRange<Double>) -> Bool {
                values.count == 3 && values.allSatisfy { range.contains($0) }
            }
            return triple(at, -100...100) && triple(size, 1...200)
                && (angles.map { triple($0, -360...360) } ?? true) && Visual.validName(label)
        }
    }

    /// A bounded detail from an image already shared for this turn. There is
    /// no additional capture. Only a downsampled in-memory crop is displayed.
    public struct Photo: Codable, Equatable, Sendable {
        public let screen: Int
        public let x: Double
        public let y: Double
        public let x2: Double
        public let y2: Double

        fileprivate func valid(on screens: Set<Int>) -> Bool {
            screens.contains(screen) && [x, y, x2, y2].allSatisfy { (0...1000).contains($0) }
                && x2 - x >= 20 && y2 - y >= 20
        }

        public func crop(in size: CGSize) -> CGRect {
            let sx = Double(size.width) / 1000, sy = Double(size.height) / 1000
            let box = CGRect(x: x * sx, y: y * sy, width: (x2 - x) * sx, height: (y2 - y) * sy)
            return box.integral.intersection(CGRect(origin: .zero, size: size))
        }
    }

    public let scene: Scene?
    public let sketch: [Stroke]?
    public let model: [Part]?
    public let photo: Photo?

    public var rotates: Bool { scene?.rotates == true || model != nil }
    public var parts: [String] {
        if let scene { return scene.parts }
        if let model { return model.map(\.label) }
        return []
    }

    private static func validName(_ value: String) -> Bool {
        !value.trimmed.isEmpty && value.count <= 28 && value.utf8.count <= 120 && value.isSingleLine
    }

    func valid(on screens: Set<Int>, focus: Int?, markedScreen: Int?) -> Bool {
        let variants = [scene != nil, sketch != nil, model != nil, photo != nil]
        guard variants.filter({ $0 }).count == 1 else { return false }
        if let focus, !(focus > 0 && focus <= (sketch?.count ?? parts.count)) { return false }
        if let photo { return photo.valid(on: screens) && (markedScreen == nil || markedScreen == photo.screen) }
        if let sketch { return (1...20).contains(sketch.count) && sketch.allSatisfy(\.valid) }
        if let model { return (1...18).contains(model.count) && model.allSatisfy(\.valid) }
        return scene != nil
    }
}
