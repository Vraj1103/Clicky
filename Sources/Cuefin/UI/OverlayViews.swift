import AppKit
import CuefinCore
import SwiftUI

private extension Visual.Ink {
    var nativeColor: Color {
        switch self {
        case .blue: return .ocean
        case .teal: return Color(red: 0.012, green: 0.49, blue: 0.50)
        case .amber: return Color(red: 0.70, green: 0.35, blue: 0.04)
        case .rose: return Color(red: 0.77, green: 0.24, blue: 0.33)
        case .purple: return Color(red: 0.46, green: 0.33, blue: 0.75)
        case .slate: return Color(red: 0.26, green: 0.32, blue: 0.42)
        case .green: return Color(red: 0.16, green: 0.50, blue: 0.28)
        }
    }
}

/// Convert from model coordinates to AppKit points, then into the overlay's top-left space.
struct MarkLayer: View {
    let drawing: Drawing
    let display: CGRect
    let color: Color
    var animate = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(drawing.marks.enumerated()), id: \.offset) { i, mark in
                if let area = drawing.areas.first(where: { $0.index == mark.screen }), area.display == display {
                    InkMark(mark: mark, area: area, color: mark.color?.nativeColor ?? color,
                            animate: animate, lesson: drawing.lesson != nil, order: i)
                }
            }
        }
        .frame(width: display.width, height: display.height)
        .allowsHitTesting(false)
    }
}

private struct InkMark: View {
    let mark: Mark
    let area: CaptureArea
    let color: Color
    let animate: Bool
    let lesson: Bool
    let order: Int
    @State private var visible = false
    @State private var labeled = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private func local(_ p: CGPoint) -> CGPoint {
        let target = area.canvas.desktopPoint(p)
        return CGPoint(x: target.x - area.display.minX, y: area.display.maxY - target.y)
    }

    private var complete: Bool { !animate || reduced }
    private var duration: Double { lesson ? 0.61 : 0.27 }
    private var startTime: Double { lesson ? Double(order) * 0.74 : 0 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            let path = stroke()
            let drawn: CGFloat = complete || visible ? 1 : 0
            if mark.type == .ring || mark.type == .box || mark.type == .point {
                path.fill(color.opacity(0.10)).opacity(complete || labeled ? 1 : 0)
            }
            path.trim(from: 0, to: drawn)
                .stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: 6.8, lineCap: .round, lineJoin: .round))
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            path.trim(from: 0, to: drawn)
                .stroke(color, style: StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
            if let label = mark.label, !label.isEmpty { badge(label) }
        }
        .frame(width: area.display.width, height: area.display.height)
        .onAppear {
            guard !complete else { return }
            withAnimation(.easeInOut(duration: duration).delay(startTime)) { visible = true }
            withAnimation(.easeOut(duration: 0.22).delay(startTime + duration * 0.73)) { labeled = true }
        }
    }

    @ViewBuilder private func badge(_ label: String) -> some View {
        let display = area.display
        let start = local(mark.start), end = local(mark.end), target = local(mark.target)
        let width = min(270, max(75, CGFloat(label.count) * 8 + 24))
        let above = min(start.y, end.y) - 42
        let beside = above < 35 && (mark.type == .point || mark.type == .note)
        let offset = beside ? (target.x > width + 46 ? -1.0 : 1.0) * (width/2 + 39) : 0
        let x = min(display.width - width/2 - 10, max(width/2 + 10, target.x + offset))
        let desiredY = beside ? target.y : (above < 35 ? max(start.y, end.y) + 45 : above)
        let y = max(22, min(display.height - 22, desiredY))
        if lesson && (mark.type == .note || mark.type == .arrow) {
            let leader = Path { p in
                p.move(to: target)
                p.addLine(to: CGPoint(x: x, y: y))
            }
            leader.stroke(.white, lineWidth: 4).opacity(complete || labeled ? 1 : 0)
            leader.stroke(color, lineWidth: 2).opacity(complete || labeled ? 1 : 0)
        }
        Text(verbatim: label)
            .font(.rounded(13, .bold)).lineLimit(1).minimumScaleFactor(0.75)
            .padding(.vertical, 7).padding(.horizontal, 13).frame(maxWidth: width)
            .foregroundStyle(.white).background(color, in: Capsule())
            .overlay(Capsule().stroke(.white, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
            .scaleEffect(complete || labeled ? 1 : 0.85)
            .opacity(complete || labeled ? 1 : 0)
            .position(x: x, y: y)
    }

    private func stroke() -> Path {
        let a = local(mark.start), b = local(mark.end)
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        var p = Path()
        switch mark.type {
        case .point: p.addEllipse(in: CGRect(x: a.x - 21, y: a.y - 21, width: 42, height: 42))
        case .ring:
            if lesson {
                // Subtle overshoot like a pen lifting off the page. Keep
                // perturbations below two points, including on a large screen.
                for i in 0...99 {
                    let t = CGFloat(i) * .pi / 48 - .pi * 0.86
                    let wiggle = min(1.6, min(rect.width, rect.height) * 0.04)
                    let x = rect.midX + (rect.width/2 + wiggle * sin(3*t)) * cos(t)
                    let y = rect.midY + (rect.height/2 + wiggle * cos(5*t)) * sin(t)
                    let v = CGPoint(x: x, y: y)
                    if i == 0 { p.move(to: v) } else { p.addLine(to: v) }
                }
            } else { p.addEllipse(in: rect) }
        case .box: p.addRoundedRect(in: rect, cornerSize: CGSize(width: 8, height: 8))
        case .line, .arrow:
            p.move(to: a)
            var previous = a
            if let via = mark.via {
                for i in stride(from: 0, to: via.count - 1, by: 2) {
                    let next = local(CGPoint(x: via[i], y: via[i + 1]))
                    p.addLine(to: next)
                    if next != b { previous = next }
                }
            }
            p.addLine(to: b)
            if mark.type == .arrow {
                let angle = atan2(b.y - previous.y, b.x - previous.x)
                let length = min(19, hypot(b.x - previous.x, b.y - previous.y) * 0.35)
                for offset in [-0.55, 0.55] {
                    p.move(to: b)
                    p.addLine(to: CGPoint(x: b.x - length * cos(angle + offset),
                                          y: b.y - length * sin(angle + offset)))
                }
            }
        case .note: p.addEllipse(in: CGRect(x: a.x - 4, y: a.y - 4, width: 8, height: 8))
        }
        return p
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
