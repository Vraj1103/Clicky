import CuefinCore
import SwiftUI

/// Both shapes and text are rendered by native views, never model-supplied markup.
struct ExplanationOverlay: View {
    let frame: LessonFrame
    let displaySize: CGSize
    let card: CGRect
    let anchor: CGPoint?
    let color: Color
    let subtitles: Bool
    var animate = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var shown = false
    private var visible: Bool { shown || reduced || !animate }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let anchor, !card.insetBy(dx: -44, dy: -44).contains(anchor) {
                let path = connector(from: anchor)
                path.trim(from: 0, to: visible ? 1 : 0)
                    .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                path.trim(from: 0, to: visible ? 1 : 0)
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [6, 5]))
            }
            board
                .frame(width: card.width, height: card.height)
                .position(x: card.midX, y: card.midY)
                .offset(y: visible ? 0 : 8)
                .opacity(visible ? 1 : 0)
        }
        .frame(width: displaySize.width, height: displaySize.height)
        .allowsHitTesting(false)
        .onAppear {
            guard !reduced && animate else { return }
            withAnimation(.easeOut(duration: 0.48)) { shown = true }
        }
    }

    private func connector(from point: CGPoint) -> Path {
        let destination = CGPoint(x: card.midX, y: card.midY)
        let dx = destination.x - point.x, dy = destination.y - point.y
        let length = max(1, hypot(dx, dy))
        let start = CGPoint(x: point.x + 32 * dx / length, y: point.y + 32 * dy / length)
        var path = Path()
        path.move(to: start)
        path.addCurve(to: destination, control1: CGPoint(x: start.x + dx * 0.42, y: start.y),
                      control2: CGPoint(x: destination.x - dx * 0.42, y: destination.y))
        return path
    }

    private var board: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Fin(color: color).frame(width: 21, height: 21)
                Text("CUEFIN   /   EXPLAIN").tracking(1.4)
                Spacer()
                Text("\(frame.index + 1) OF \(frame.explanation.steps.count)").monospacedDigit()
            }
            .font(.rounded(10.5, .bold)).foregroundStyle(.white.opacity(0.75))
            HStack(spacing: 5) {
                ForEach(frame.explanation.steps.indices, id: \.self) { i in
                    Capsule().fill(i <= frame.index ? color : Color.white.opacity(0.18)).frame(height: 3)
                }
            }.accessibilityHidden(true)
            Text(verbatim: frame.step.title)
                .font(.rounded(19, .bold)).lineLimit(1).minimumScaleFactor(0.7)
            if !frame.step.flow.isEmpty {
                HStack(spacing: 5) {
                    ForEach(frame.step.flow.indices, id: \.self) { index in
                        if index > 0 {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                                .accessibilityHidden(true)
                        }
                        node(index)
                    }
                }
            }
            if subtitles {
                Text(verbatim: frame.step.line)
                    .font(.rounded(14)).lineSpacing(2).lineLimit(4).minimumScaleFactor(0.76)
                    .foregroundStyle(.white.opacity(0.90))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(Color(red: 0.063, green: 0.088, blue: 0.15).opacity(0.98),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.2)))
        .shadow(color: .black.opacity(0.25), radius: 15, y: 6)
    }

    private func node(_ index: Int) -> some View {
        let flow = frame.step.flow
        let active = frame.step.focus == index + 1
        let visited = frame.explanation.steps.prefix(frame.index).contains {
            $0.flow == flow && $0.focus == index + 1
        }
        let background = active ? color.opacity(0.72) : (visited ? color.opacity(0.30) : Color.white.opacity(0.09))
        let border = active || visited ? color : Color.white.opacity(0.14)
        return Text(verbatim: flow[index])
            .font(.rounded(13, .semibold)).lineLimit(2).multilineTextAlignment(.center)
            .minimumScaleFactor(0.72).padding(.horizontal, 5)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(background, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(border, lineWidth: 1.5))
            .accessibilityValue(active ? "Current" : visited ? "Visited" : "")
            .scaleEffect(visible ? 1 : 0.87)
            .opacity(visible ? 1 : 0)
            .animation(reduced || !animate ? nil : .easeOut(duration: 0.26).delay(0.10 * Double(index)), value: visible)
    }
}
