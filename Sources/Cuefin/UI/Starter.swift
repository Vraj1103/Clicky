import CuefinCore
import SwiftUI

extension InteractionMode {
    var symbol: String {
        switch self {
        case .guide: return "cursorarrow.rays"
        case .explain: return "rectangle.3.group"
        case .agent: return "hand.tap"
        }
    }

    var hint: String {
        switch self {
        case .guide: return "Ask a question or get help finding the next click."
        case .explain: return "See a diagram unfold step by step, even without sharing a screen."
        case .agent: return "Review each proposed action before it runs."
        }
    }

    var placeholder: String {
        switch self {
        case .guide: return "Ask Cuefin…"
        case .explain: return "What would you like to understand?"
        case .agent: return "Describe a task…"
        }
    }
}

struct ModePicker: View {
    @ObservedObject var model: Companion
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 2) {
            ForEach(InteractionMode.allCases, id: \.self) { mode in
                let active = model.mode == mode
                let unavailable = mode == .agent && model.preferences.model.textOnly
                let hint = unavailable ? "Agent needs a model with image input." : mode.hint
                Button {
                    withAnimation(reduced ? nil : .easeOut(duration: 0.19)) { model.mode = mode }
                    model.focusRequest = UUID()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbol)
                        Text(mode.rawValue.capitalized)
                    }
                    .font(.rounded(13, active ? .bold : .medium))
                    .foregroundStyle(active ? Color.ink : Color.primary.opacity(0.72))
                    .frame(maxWidth: .infinity).frame(height: 32)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.tile).shadow(color: .black.opacity(0.10), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "selection", in: selection)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(unavailable)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityHint(hint).help(hint)
            }
        }
        .padding(3).background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))
        .disabled(model.paused || model.isBusy || model.review != nil)
        .accessibilityElement(children: .contain).accessibilityLabel("Mode")
        .frame(maxWidth: 440)
    }
}

struct Starter: View {
    @ObservedObject var model: Companion
    let height: CGFloat
    private var compact: Bool { height < 280 }
    private var screenOff: Bool { model.preferences.sharing == .off }

    private var heading: String {
        switch model.mode {
        case .guide: return "What can I help with?"
        case .explain: return "Let’s draw it out."
        case .agent: return "What should we do?"
        }
    }

    var body: some View {
        VStack(spacing: compact ? 7 : 9) {
            if height >= 400 { illustration }
            if height >= 225 { Text(heading).font(.rounded(compact ? 19 : 25, .bold)).tracking(-0.6) }
            if model.mode == .guide, model.chord != .off {
                HStack(spacing: 5) {
                    Text("Hold")
                    ForEach(model.chord.rawValue.split(separator: " ").map(String.init), id: \.self) { key in Keycap(key) }
                    Text("to talk, or type below.")
                }.font(.rounded(13)).foregroundStyle(.secondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Hold \(model.chord.spoken) to talk, or type below.")
            } else {
                Text(model.mode.hint).font(.system(size: compact ? 13 : 14)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 292)
            }
            VStack(spacing: 0) {
                if screenOff && !model.preferences.model.textOnly {
                    ShortcutRow(icon: "display", title: "Share this display when I ask", tint: .ink, compact: compact) {
                        if Capability.screen.granted { model.preferences.capture = .display }
                        else { model.settings(.privacy) }
                    }
                    Divider().padding(.leading, 51)
                } else if !screenOff {
                    if model.mode == .agent {
                        draft("viewfinder", "Click the search field", "Click the search field.")
                    } else {
                        draft("viewfinder", "Explain what’s on my screen", "Explain what’s on my screen.")
                    }
                    Divider().padding(.leading, 51)
                }
                switch model.mode {
                case .guide:
                    draft("point.topleft.down.to.point.bottomright.curvepath", "Walk me through a task", "Walk me through how to ")
                    Divider().padding(.leading, 51)
                    draft("command", "Find a keyboard shortcut", "What’s the Mac shortcut for ")
                case .explain:
                    draft("paperplane", "How does a plane fly?", "Draw how a wing creates lift.")
                    Divider().padding(.leading, 51)
                    draft("arrow.triangle.branch", "Map a process", "Show me, step by step, how ")
                case .agent:
                    draft("cursorarrow", "Click a button", "Click the button labeled ")
                    Divider().padding(.leading, 51)
                    draft("arrow.down", "Scroll down one step", "Scroll down one step.")
                }
            }.tile(17).padding(.top, compact ? 0 : 17).frame(maxWidth: 346)
        }
        .padding(.horizontal, 20).padding(.vertical, compact ? 5 : 16)
    }

    private var illustration: some View {
        ZStack {
            Dots(spacing: 14).frame(width: 260, height: 102)
                .mask(RadialGradient(colors: [.black, .clear], center: .center, startRadius: 25, endRadius: 126))
            let tint = model.preferences.cursorColor.tint
            Ellipse().trim(from: 0.12, to: 0.92)
                .stroke(tint.opacity(0.62), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [3, 5]))
                .frame(width: 131, height: 54).rotationEffect(.degrees(-18))
            Fin(color: tint).frame(width: 64, height: 64)
                .shadow(color: tint.opacity(0.25), radius: 6, y: 4)
                .rotationEffect(.degrees(7))
            Image(systemName: model.mode.symbol).font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.ink).frame(width: 30, height: 30)
                .background(Color.tile, in: Circle()).shadow(color: .black.opacity(0.1), radius: 4, y: 2)
                .offset(x: 48, y: -23)
        }.accessibilityHidden(true)
    }

    private func draft(_ icon: String, _ title: String, _ prompt: String) -> some View {
        ShortcutRow(icon: icon, title: title, tint: .primary, compact: compact) { model.prepareDraft(prompt) }
            .disabled(!model.compose.trimmed.isEmpty)
            .help(model.compose.trimmed.isEmpty ? "Draft a question" : "Finish or clear your draft first.")
    }
}

private struct ShortcutRow: View {
    let icon: String
    let title: String
    let tint: Color
    let compact: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 26, height: 26)
                    .foregroundStyle(Color.ink)
                Text(title).font(.rounded(14, .medium)).foregroundStyle(tint)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(hover ? Color.ink : Color.secondary)
            }
            .padding(.horizontal, 10).frame(height: compact ? 31 : 44)
            .background(Color.ocean.opacity(hover ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 11))
            .padding(3).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
    }
}
