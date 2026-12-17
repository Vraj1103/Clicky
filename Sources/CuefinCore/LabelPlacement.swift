import Foundation

/// Display-local rectangles with a top-left origin. Keep annotations off their
/// targets, including targets that appear later in the model's response.
package enum LabelPlacement {
    package static func frames(in bounds: CGRect, targets: [CGRect], sizes: [CGSize?]) -> [CGRect?] {
        precondition(targets.count == sizes.count)
        var occupied = targets.map { $0.insetBy(dx: -6, dy: -6) }
        return zip(targets, sizes).map { target, size in
            guard let size else { return nil }
            let w = min(bounds.width, size.width), h = min(bounds.height, size.height)
            let x = target.midX - w / 2, y = target.midY - h / 2
            let above = target.minY - h - 11, below = target.maxY + 11
            let left = target.minX - w - 11, right = target.maxX + 11
            let candidates = [
                (x, above), (left, y), (right, y), (x, below),
                (left, above), (right, above), (left, below), (right, below),
                (x, above - h - 10), (x, below + h + 10)
            ]
            var best = CGRect.zero
            var leastArea = CGFloat.infinity
            for (x, y) in candidates {
                let rect = CGRect(x: max(bounds.minX, min(bounds.maxX - w, x)),
                                  y: max(bounds.minY, min(bounds.maxY - h, y)), width: w, height: h)
                let area = occupied.reduce(CGFloat.zero) { sum, obstacle in
                    let overlap = rect.intersection(obstacle)
                    return overlap.isNull ? sum : sum + overlap.width * overlap.height
                }
                if area < leastArea {
                    best = rect
                    leastArea = area
                }
                if area == 0 { break }
            }
            occupied.append(best.insetBy(dx: -7, dy: -7))
            return best
        }
    }
}
