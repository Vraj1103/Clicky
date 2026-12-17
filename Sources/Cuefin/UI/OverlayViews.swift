import AppKit
import CuefinCore
import SwiftUI

/// Resolve crop and display coordinates once. The lesson uses the same frames
/// to keep the board away from both the highlights and their labels.
struct PlacedMark {
    let mark: Mark
    let start: CGPoint
    let end: CGPoint
    let target: CGRect
    var label: CGRect?

    static func layout(_ drawing: Drawing, on display: CGRect) -> [PlacedMark] {
        var result: [PlacedMark] = drawing.marks.compactMap { mark in
            guard let area = drawing.areas.first(where: { $0.index == mark.screen }),
                  area.display == display else { return nil }
            func local(_ p: CGPoint) -> CGPoint {
                let point = area.canvas.desktopPoint(p)
                return CGPoint(x: point.x - display.minX, y: display.maxY - point.y)
            }
            let a = local(mark.start), b = local(mark.end)
            let pad: CGFloat = mark.type == .point ? 21 : 5
            let target = CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
                                width: abs(a.x - b.x), height: abs(a.y - b.y))
                .insetBy(dx: -pad, dy: -pad)
            return PlacedMark(mark: mark, start: a, end: b, target: target)
        }
        let sizes: [CGSize?] = result.map { item in
            guard let label = item.mark.label, !label.isEmpty else { return nil }
            let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            let width = ceil((label as NSString).size(withAttributes: [.font: font]).width) + 34
            let lines = min(3, max(1, ceil((width - 30) / 207)))
            return CGSize(width: min(250, max(68, width)), height: 14 + 17 * lines)
        }
        let bounds = CGRect(x: 10, y: 35, width: display.width - 20, height: display.height - 45)
        let frames = LabelPlacement.frames(in: bounds, targets: result.map(\.target), sizes: sizes)
        for i in result.indices { result[i].label = frames[i] }
        return result
    }
}

struct MarkLayer: View {
    let drawing: Drawing
    let display: CGRect
    let color: Color
    var animate = true
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let items = PlacedMark.layout(drawing, on: display)
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                if let frame = item.label {
                    leader(from: frame, to: item.target)
                }
                shape(item.mark, from: item.start, to: item.end)
            }
            ForEach(items.indices, id: \.self) { i in
                if let label = items[i].mark.label, let frame = items[i].label {
                    HStack(spacing: 6) {
                        Circle().fill(color).frame(width: 7, height: 7)
                        Text(verbatim: label)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(3).minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 9).frame(width: frame.width, height: frame.height)
                    .foregroundStyle(Color.primary).tile(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(color.opacity(0.65), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.20), radius: 5, y: 3)
                    .position(x: frame.midX, y: frame.midY)
                }
            }
        }
        .frame(width: display.width, height: display.height)
        .opacity(visible || reduced || !animate ? 1 : 0)
        .onAppear {
            guard animate && !reduced else { visible = true; return }
            withAnimation(.easeOut(duration: drawing.lesson == nil ? 0.32 : 0.48)) { visible = true }
        }
        .allowsHitTesting(false)
    }

    private func leader(from frame: CGRect, to target: CGRect) -> some View {
        let path = Path { path in
            path.move(to: CGPoint(x: frame.midX, y: frame.midY))
            path.addLine(to: CGPoint(x: min(target.maxX, max(target.minX, frame.midX)),
                                     y: min(target.maxY, max(target.minY, frame.midY))))
        }
        return path.stroke(.white.opacity(0.9), lineWidth: 3.5)
            .overlay(path.stroke(color, lineWidth: 1.8))
    }

    @ViewBuilder private func shape(_ mark: Mark, from a: CGPoint, to b: CGPoint) -> some View {
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        let path: Path = {
            var p = Path()
            switch mark.type {
            case .point:
                p.addEllipse(in: CGRect(x: a.x - 21, y: a.y - 21, width: 42, height: 42))
            case .ring: p.addEllipse(in: rect)
            case .box: p.addRoundedRect(in: rect, cornerSize: CGSize(width: 8, height: 8))
            case .line, .arrow:
                p.move(to: a)
                p.addLine(to: b)
                if mark.type == .arrow {
                    let angle = atan2(b.y - a.y, b.x - a.x)
                    let length = min(19, hypot(b.x - a.x, b.y - a.y) * 0.35)
                    for offset in [-0.55, 0.55] {
                        p.move(to: b)
                        p.addLine(to: CGPoint(x: b.x - length * cos(angle + offset),
                                              y: b.y - length * sin(angle + offset)))
                    }
                }
            case .note: p.addEllipse(in: CGRect(x: a.x - 4, y: a.y - 4, width: 8, height: 8))
            }
            return p
        }()
        if mark.type == .ring || mark.type == .box || mark.type == .point {
            path.fill(color.opacity(0.095))
        }
        let drawn: CGFloat = visible || reduced || !animate ? 1 : 0
        path.trim(from: 0, to: drawn)
            .stroke(.white.opacity(0.94), style: StrokeStyle(lineWidth: 6.5, lineCap: .round, lineJoin: .round))
            .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
        path.trim(from: 0, to: drawn)
            .stroke(color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
    }
}

@MainActor final class CursorFace: ObservableObject {
    @Published var color: FinColor = .ocean
    @Published var blink = false
    @Published var flipX = false
    @Published var flipY = false
    @Published var looking = CGSize.zero
    @Published var busy = false
    @Published var listening = false
}

struct CursorView: View {
    @ObservedObject var face: CursorFace
    var body: some View {
        ZStack {
            Fin(color: face.color.tint, blink: face.blink, looking: face.looking)
                .frame(width: 34, height: 34)
                .scaleEffect(x: face.flipX ? -1 : 1, y: face.flipY ? -1 : 1)
                .shadow(color: .black.opacity(0.25), radius: 2.5, y: 1.5)
            if face.busy || face.listening {
                Circle().fill(face.listening ? Color.red : Color.orange)
                    .frame(width: 9, height: 9).overlay(Circle().stroke(.white, lineWidth: 1.6)).offset(x: 11, y: 10)
            }
        }.frame(width: 52, height: 52)
    }
}

struct LiveBadge: View {
    @ObservedObject var model: Companion
    var body: some View {
        HStack(spacing: 9) {
            if model.phase == .listening {
                AudioMeter(level: model.level, color: Color(red: 0.4, green: 0.78, blue: 1))
            } else {
                Fin(color: model.preferences.cursorColor.tint).frame(width: 21, height: 21)
            }
            Text(model.dictating ? "Dictating" : model.phase.rawValue)
                .font(.rounded(13, .semibold))
            Text("esc").font(.rounded(10, .semibold)).foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, 5).padding(.vertical, 3)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.3)))
        }
        .padding(.horizontal, 15).frame(height: 42).foregroundStyle(.white)
        .background(Color(white: 0.065).opacity(0.96), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.22), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.2), radius: 7, y: 4)
        .frame(width: 275, height: 70)
    }
}

struct Captions: View {
    @ObservedObject var model: Companion
    var text: String {
        let sentence = model.phase == .listening ? model.currentQuestion : model.caption
        if sentence.count > 260 { return "…" + sentence.suffix(260) }
        return sentence
    }

    var body: some View {
        Text(text)
            .font(.rounded(16, .medium)).lineSpacing(3).multilineTextAlignment(.center)
            .foregroundStyle(.white).lineLimit(4).truncationMode(.head)
            .padding(.vertical, 12).padding(.horizontal, 19)
            .background(Color(white: 0.08).opacity(0.93), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.18)))
            .shadow(color: .black.opacity(0.2), radius: 6, y: 3).padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}
