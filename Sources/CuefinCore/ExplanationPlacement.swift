import Foundation

/// Top-left display-local points. Prefer a clear corner near the target. The
/// model cannot place arbitrary floating cards over the user's interface.
package enum ExplanationPlacement {
    package static func card(in bounds: CGRect, size: CGSize, avoiding obstacles: [CGRect]) -> CGRect {
        let width = min(bounds.width, size.width), height = min(bounds.height, size.height)
        let xs = [bounds.maxX - width, bounds.minX, bounds.midX - width / 2]
        let ys = [bounds.midY - height / 2, bounds.minY, bounds.maxY - height]
        var best = CGRect.zero
        var leastArea = CGFloat.infinity
        for x in xs {
            for y in ys {
                let candidate = CGRect(x: x, y: y, width: width, height: height)
                let area = obstacles.reduce(CGFloat.zero) { sum, obstacle in
                    let overlap = candidate.intersection(obstacle)
                    return overlap.isNull ? sum : sum + overlap.width * overlap.height
                }
                if area < leastArea {
                    best = candidate
                    leastArea = area
                }
                if area == 0 { return best }
            }
        }
        return best
    }
}
