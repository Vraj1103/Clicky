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
            guard !reduced && animate else { shown = true; return }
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
            HStack(spacing: 7) {
                Fin(color: color, edged: false).frame(width: 20, height: 20)
                Text("Cuefin").font(.rounded(14, .bold))
                Spacer()
                HStack(spacing: 4) {
                    ForEach(frame.explanation.steps.indices, id: \.self) { i in
                        Capsule().fill(i <= frame.index ? color : Color.primary.opacity(0.15))
                            .frame(width: i == frame.index ? 19 : 8, height: 5)
                    }
                }.accessibilityHidden(true)
                Text("Step \(frame.index + 1) of \(frame.explanation.steps.count)")
                    .font(.rounded(12, .semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(verbatim: frame.step.title)
                .font(.rounded(21, .bold)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.7)
            if !frame.step.flow.isEmpty {
                HStack(spacing: 5) {
                    ForEach(frame.step.flow.indices, id: \.self) { index in
                        if index > 0 {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        node(index)
                    }
                }.padding(.vertical, 4)
            }
            if subtitles {
                Text(verbatim: frame.step.line)
                    .font(.system(size: 14)).lineSpacing(2).lineLimit(4).minimumScaleFactor(0.76)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Dots(spacing: 13).opacity(0.55)
                .mask(LinearGradient(colors: [.clear, .black, .clear], startPoint: .top, endPoint: .bottom))
        }
        .tile(21)
        .shadow(color: .black.opacity(0.22), radius: 16, y: 7)
    }

    private func node(_ index: Int) -> some View {
        let flow = frame.step.flow
        let active = frame.step.focus == index + 1
        let visited = frame.explanation.steps.prefix(frame.index).contains {
            $0.flow == flow && $0.focus == index + 1
        }
        let tint: Color = [Color.ocean, .purple, .teal, .orange][index % 4]
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Text(verbatim: flow[index])
            .font(.rounded(13, active ? .bold : .semibold)).lineLimit(2).multilineTextAlignment(.center)
            .minimumScaleFactor(0.72).padding(.horizontal, 5)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(tint.opacity(active ? 0.20 : 0.09), in: shape)
            .overlay(shape.strokeBorder(tint.opacity(active ? 1 : 0.38), lineWidth: active ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if active || visited {
                    Image(systemName: active ? "arrow.down.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white, Color.actionBlue)
                        .background(Color.tile, in: Circle())
                        .offset(x: 4, y: -7).accessibilityHidden(true)
                }
            }
            .accessibilityValue(active ? "Current" : visited ? "Visited" : "")
            .scaleEffect(visible ? 1 : 0.87)
            .opacity(visible ? 1 : 0)
            .animation(reduced || !animate ? nil : .easeOut(duration: 0.26).delay(0.10 * Double(index)), value: visible)
    }
}
