import AppKit
import CuefinCore
import SwiftUI

/// Convert from model coordinates to AppKit points, then into the overlay's top-left space.
struct MarkLayer: View {
    let drawing: Drawing
    let display: CGRect
    let color: Color
    var animate = true
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private func local(_ p: CGPoint, _ area: CaptureArea) -> CGPoint {
        let target = area.canvas.desktopPoint(p)
        return CGPoint(x: target.x - display.minX, y: display.maxY - target.y)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(drawing.marks.enumerated()), id: \.offset) { _, mark in
                if let area = drawing.areas.first(where: { $0.index == mark.screen }), area.display == display {
                    let start = local(mark.start, area)
                    let end = local(mark.end, area)
                    let target = local(mark.target, area)
                    shape(mark, from: start, to: end)
                    if let label = mark.label, !label.isEmpty {
                        let width = min(250, max(75, CGFloat(label.count) * 8 + 24))
                        let above = min(start.y, end.y) - 45
                        let beside = above < 35 && (mark.type == .point || mark.type == .note)
                        let offset = beside ? (target.x > width + 46 ? -1.0 : 1.0) * (width/2 + 39) : 0
                        let x = min(display.width - width/2 - 10, max(width/2 + 10, target.x + offset))
                        let desiredY = beside ? target.y : (above < 35 ? max(start.y, end.y) + 49 : above)
                        let y = max(22, min(display.height - 22, desiredY))
                        Text(label)
                            .font(.rounded(13, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                            .padding(.vertical, 7).padding(.horizontal, 13).frame(maxWidth: width)
                            .foregroundStyle(.white).background(color, in: Capsule())
                            .overlay(Capsule().stroke(.white, lineWidth: 1.5))
                            .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
                            .position(x: x, y: y)
                    }
                }
            }
        }
        .frame(width: display.width, height: display.height)
        .opacity(visible || !animate ? 1 : 0)
        .onAppear {
            let duration = drawing.lesson == nil ? 0.23 : 0.55
            withAnimation(reduced ? nil : .easeOut(duration: duration)) { visible = true }
        }
        .allowsHitTesting(false)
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
        let drawn: CGFloat = drawing.lesson == nil || visible || reduced || !animate ? 1 : 0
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
