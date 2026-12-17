import SwiftUI
import CuefinCore

extension Color {
    static let ocean = FinColor.ocean.tint
    // Separate ink from the saturated cursor color so small labels work in both appearances.
    static let ink = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.57, green: 0.75, blue: 1, alpha: 1)
            : NSColor(srgbRed: 0.10, green: 0.31, blue: 0.80, alpha: 1)
    })
    static let actionBlue = Color(red: 0.12, green: 0.34, blue: 0.87)
    static let panelPaper = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.085, green: 0.097, blue: 0.125, alpha: 1)
            : NSColor(srgbRed: 0.968, green: 0.974, blue: 0.988, alpha: 1)
    })
    static let tile = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.14, green: 0.157, blue: 0.195, alpha: 1)
            : NSColor.white
    })
    static let hairline = Color.primary.opacity(0.1)
}

extension Font {
    static func rounded(_ size: CGFloat, _ weight: Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

struct FinShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func xy(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            .init(x: rect.minX + x * rect.width / 100, y: rect.minY + y * rect.height / 100)
        }
        p.move(to: xy(6, 12))
        p.addCurve(to: xy(17, 5), control1: xy(4, 5), control2: xy(11, 2))
        p.addCurve(to: xy(81, 31), control1: xy(38, 13), control2: xy(64, 20))
        p.addCurve(to: xy(93, 51), control1: xy(91, 37), control2: xy(97, 44))
        p.addCurve(to: xy(72, 62), control1: xy(90, 58), control2: xy(82, 58))
        p.addCurve(to: xy(62, 72), control1: xy(66, 64), control2: xy(64, 66))
        p.addCurve(to: xy(49, 94), control1: xy(58, 83), control2: xy(57, 92))
        p.addCurve(to: xy(31, 81), control1: xy(42, 97), control2: xy(36, 90))
        p.addCurve(to: xy(6, 12), control1: xy(20, 62), control2: xy(12, 34))
        p.closeSubpath()
        return p
    }
}

/// A single vector mark shared by the menu, onboarding, live pointer and application icon.
struct Fin: View {
    var color: Color = .ocean
    var blink = false
    var looking = CGSize.zero
    var edged = true

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                if edged {
                    FinShape().stroke(.white, style: StrokeStyle(lineWidth: side * 0.103, lineJoin: .round))
                }
                FinShape()
                    .fill(LinearGradient(colors: [color, color, color.opacity(0.82)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .background(FinShape().fill(Color.black))
                FinShape().stroke(Color.black.opacity(0.07), lineWidth: side * 0.018)
                ForEach([0, 1], id: \.self) { index in
                    let left = index == 0
                    ZStack {
                        Ellipse().fill(.white)
                        Ellipse().fill(Color(red: 0.045, green: 0.09, blue: 0.18))
                            .frame(width: side * 0.079, height: side * 0.139)
                            .offset(x: side * (looking.width * 0.032 - 0.012),
                                    y: side * (looking.height * 0.032 - 0.009))
                    }
                    .frame(width: side * 0.174, height: side * 0.274)
                    .scaleEffect(x: 1, y: blink ? 0.09 : 1)
                    .rotationEffect(.degrees(-13))
                    .position(x: side * (left ? 0.365 : 0.578), y: side * (left ? 0.466 : 0.401))
                }
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct Dots: View {
    var spacing: CGFloat = 16
    var body: some View {
        SwiftUI.Canvas { context, size in
            var dots = Path()
            for x in stride(from: spacing / 2, through: size.width, by: spacing) {
                for y in stride(from: spacing / 2, through: size.height, by: spacing) {
                    dots.addEllipse(in: CGRect(x: x, y: y, width: 1.4, height: 1.4))
                }
            }
            context.fill(dots, with: .color(.secondary.opacity(0.21)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct IconButton: View {
    let icon: String
    let title: String
    var selected: Bool = false
    var color: Color = .primary
    var size: CGFloat = 29
    let action: () -> Void
    @State private var hover = false

    init(_ icon: String, _ title: String, selected: Bool = false, color: Color = .primary,
         size: CGFloat = 29, action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.selected = selected
        self.color = color
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium))
                .foregroundStyle(selected ? Color.ink : color.opacity(hover ? 1 : 0.72))
                .frame(width: size, height: size)
                .background(selected ? Color.ocean.opacity(0.12) : Color.primary.opacity(hover ? 0.075 : 0), in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hover = $0 }
    }
}

struct Filled: ButtonStyle {
    var tint: Color = .actionBlue
    var compact = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(compact ? 13 : 15, .semibold))
            .padding(.horizontal, compact ? 13 : 18)
            .frame(maxWidth: compact ? nil : .infinity)
            .frame(height: compact ? 34 : 45)
            .foregroundStyle(.white)
            .background {
                let shape = RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                shape.fill(tint.gradient)
                    .overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: 1))
                    .shadow(color: tint.opacity(configuration.isPressed ? 0 : 0.18), radius: 5, y: 3)
            }
            .opacity(enabled ? 1 : 0.48)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(Rectangle())
    }
}

struct Quiet: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(13, .semibold))
            .padding(.horizontal, 13)
            .frame(height: 33)
            .background(Color.primary.opacity(configuration.isPressed ? 0.11 : 0.055),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

struct Keycap: View {
    var key: String
    init(_ key: String) { self.key = key }
    var body: some View {
        Text(key).font(.rounded(12, .semibold)).fixedSize()
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(Color.tile, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.primary.opacity(0.14)))
            .shadow(color: .black.opacity(0.09), radius: 0, y: 1)
    }
}

struct AudioMeter: View {
    let level: Double
    var color: Color = .ocean
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<9, id: \.self) { index in
                let scale = [0.25, 0.54, 0.75, 0.43, 1.0, 0.79, 0.52, 0.81, 0.32][index]
                Capsule().fill(color).frame(width: 3, height: 4 + 22 * min(1, level) * scale)
            }
        }.frame(height: 28).animation(.easeOut(duration: 0.09), value: level)
            .accessibilityLabel("Microphone level")
    }
}

struct SectionTitle: View {
    var title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.rounded(13, .semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    func tile(_ radius: CGFloat = 16) -> some View {
        self.background(Color.tile, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.hairline))
    }

    func field() -> some View {
        self.textFieldStyle(.plain).font(.system(size: 13)).padding(.horizontal, 12)
            .frame(minHeight: 35).tile(10)
    }

    func footnoteStyle() -> some View {
        self.font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
