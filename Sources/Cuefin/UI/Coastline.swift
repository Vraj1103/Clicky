import SwiftUI

/// The same fictional document appears in the pointing demo and the offline tour.
struct Coastline: View {
    var scale: CGFloat = 1

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.48, green: 0.76, blue: 0.98),
                                    Color(red: 1.0, green: 0.85, blue: 0.68)],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(red: 1, green: 0.96, blue: 0.76)).frame(width: 69 * scale, height: 69 * scale)
                .offset(x: 94 * scale, y: -19 * scale)
            SwiftUI.Canvas { context, size in
                let w = size.width, h = size.height
                context.fill(Path(CGRect(x: 0, y: h*0.64, width: w, height: h*0.4)),
                             with: .color(Color(red: 0.24, green: 0.6, blue: 0.76)))
                for i in 1...11 {
                    let rect = CGRect(x: w*0.665 - scale * CGFloat((i * 13) % 42), y: h*0.64 + scale * CGFloat(i * 6),
                                      width: scale * CGFloat((i*29) % 60 + 25), height: 2.2 * scale)
                    context.fill(Path(roundedRect: rect, cornerRadius: 1.1), with: .color(.white.opacity(0.53)))
                }
                func ridge(_ points: [(CGFloat, CGFloat)], _ color: Color) {
                    var path = Path()
                    for (i, point) in points.enumerated() {
                        let p = CGPoint(x: point.0 * w, y: point.1 * h)
                        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                    path.closeSubpath()
                    context.fill(path, with: .color(color))
                }
                ridge([(0,0.27),(0.09,0.32),(0.16,0.31),(0.22,0.43),(0.38,0.55),(0.42,0.62),
                       (0.51,0.665),(0.45,0.69),(0,0.69)], Color(red: 0.27, green: 0.50, blue: 0.62))
                ridge([(0,0.46),(0.13,0.49),(0.19,0.64),(0.31,0.67),(0.41,0.82),(0.39,0.87),
                       (0.25,0.9),(0.18,1),(0,1)], Color(red: 0.08, green: 0.32, blue: 0.4))
                ridge([(1,0.48),(0.93,0.53),(0.88,0.65),(0.86,0.71),(0.74,0.84),(0.72,0.94),
                       (0.62,1),(1,1)], Color(red: 0.12, green: 0.41, blue: 0.43))
                ridge([(0,0.7),(0.09,0.72),(0.21,0.89),(0.24,1),(0,1)],
                      Color(red: 0.04, green: 0.22, blue: 0.30))
            }
        }
    }
}
