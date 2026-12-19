import Foundation

extension Explanation {
    /// Small or text-only models may ignore the drawing protocol. For a few
    /// recognizable subjects we can illustrate their exact sentences offline.
    /// Do not guess at screen positions, rewrite claims, or retry a paid call.
    /// Only the visible answer enters this function, never a cue payload.
    static func matchingProse(_ text: String) -> Explanation? {
        guard text.utf8.count <= 4096, !text.contains("<"), !text.contains(">"),
              !text.contains("{"), !text.contains("`") else { return nil }
        let words = Terms(text)
        let subject: Visual.Scene
        if words.has("shuttle") && words.any("747", "shuttle carrier", "space shuttle on its back") {
            subject = .carrier
        } else if words.any("turbofan", "jet engine") && words.any("compressor", "fan", "turbine") {
            subject = .turbofan
        } else if words.any("wings", "wing", "airfoil") && words.has("lift") && words.any("air", "airflow", "pressure") {
            subject = .lift
        } else if words.any("water molecule", "water molecules", "h2o", "h₂o") &&
                  words.any("hydrogen", "h o h") && words.has("oxygen") {
            subject = .water
        } else if words.any("orbit", "orbits", "orbiting") && words.has("sun") && words.any("planet", "planets", "earth") {
            subject = .orbit
        } else if words.any("pythagorean", "right triangle") && words.has("3") && words.has("4") && words.has("5") {
            subject = .pythagoras
        } else { return nil }

        // Only split at a sentence boundary followed by whitespace, preserving
        // measurements such as 104.5, the complete answer and its original order.
        let lines = text.replacingOccurrences(of: #"(?<=[.!?])\s+|[\r\n]+"#, with: "\n", options: .regularExpression)
            .split(separator: "\n").map { String($0).trimmed }.filter { !$0.isEmpty }
        guard (2...5).contains(lines.count) else { return nil }
        var cues: [Cue] = []
        for line in lines {
            let terms = Terms(line)
            var scene = subject
            if scene == .carrier && !terms.has("747") && terms.has("lift") && terms.any("wing", "wings", "airflow") {
                scene = .lift
            }
            let focus = scene.focus(for: terms)
            let label = focus.map { scene.parts[$0 - 1] } ?? scene.overview
            cues.append(Cue(title: label, flow: nil, focus: focus, marks: nil,
                            visual: Visual(scene: scene, sketch: nil, model: nil, photo: nil)))
        }
        return Explanation(text: lines.joined(separator: "\n"), cues: cues, screens: [], matchedLocally: true)
    }
}

private struct Terms {
    let value: String
    init(_ text: String) {
        let parts = text.lowercased().split { !$0.isLetter && !$0.isNumber }
        value = " " + parts.joined(separator: " ") + " "
    }
    func has(_ phrase: String) -> Bool { value.contains(" " + phrase + " ") }
    func any(_ phrases: String...) -> Bool { phrases.contains(where: has) }
}

private extension Visual.Scene {
    var overview: String {
        switch self {
        case .carrier: return "Shuttle carrier"
        case .lift: return "Air around a wing"
        case .water: return "Water molecule"
        case .pythagoras: return "A 3–4–5 triangle"
        case .turbofan: return "Inside a turbofan"
        case .orbit: return "Planetary orbit"
        }
    }

    func focus(for words: Terms) -> Int? {
        switch self {
        case .carrier:
            if words.has("747") { return 2 }
            if words.any("tail", "fins", "stability") { return 5 }
            if words.any("mounted", "back", "on top") { return 1 }
            if words.any("engines", "engine", "thrust") { return 4 }
            if words.any("wing", "wings") { return 3 }
            if words.has("shuttle") { return 1 }
        case .lift:
            if words.any("downward", "downwards", "downwash", "air down") { return 4 }
            if words.any("lift", "upward") { return 3 }
            if words.any("airflow", "air") { return 1 }
            if words.any("wing", "wings") { return 2 }
        case .water:
            if words.any("bond", "bonds", "angle", "bent") { return 3 }
            if words.has("oxygen") { return 1 }
            if words.has("hydrogen") { return 2 }
        case .pythagoras:
            if words.any("hypotenuse", "25") { return 4 }
            if words.has("16") { return 3 }
            if words.has("9") { return 2 }
            if words.has("triangle") { return 1 }
        case .orbit:
            if words.any("gravity", "pulls", "pull") { return 3 }
            if words.any("speed", "velocity") { return 4 }
            if words.any("planet", "earth") { return 2 }
            if words.has("sun") { return 1 }
        case .turbofan:
            if words.has("fan") { return 1 }
            if words.any("compressor", "compresses") { return 2 }
            if words.any("burns", "fuel", "combustion") { return 3 }
            if words.any("turbine", "turbines") { return 4 }
            if words.any("exhaust", "nozzle", "thrust") { return 5 }
        }
        return nil
    }
}
