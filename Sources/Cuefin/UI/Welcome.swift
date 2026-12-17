import SwiftUI
import CuefinCore

struct Welcome: View {
    @ObservedObject var model: Companion
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var instruction: String {
        switch step {
        case 1: return "First, open Share in the top-right corner."
        case 2: return "Choose Copy Link to share your trip."
        default: return "How do I share my trip notes?"
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 22)
                    illustration.overlay(PanelDragArea().help("Drag to move"))
                    HStack(spacing: 7) {
                        Image(systemName: step == 0 ? "bubble.left" : "cursorarrow.rays")
                            .foregroundStyle(Color.ink)
                        Text(instruction).font(.rounded(14, .semibold))
                    }
                    .accessibilityElement(children: .combine)
                    .padding(.bottom, 14)
                    Button {
                        withAnimation(reduced ? nil : .spring(response: 0.55, dampingFraction: 0.8)) {
                            step = (step + 1) % 3
                        }
                    } label: {
                        Label(["Try pointing", "Next step", "Reset demo"][step],
                              systemImage: ["play.fill", "arrow.right", "arrow.counterclockwise"][step])
                            .foregroundStyle(Color.ink)
                    }.buttonStyle(Quiet()).accessibilityHint(instruction)
                    Spacer(minLength: 26)
                    VStack(spacing: 9) {
                        Text("Hi, I’m Cuefin.").font(.rounded(34, .bold)).tracking(-1)
                        Text("Ask about your screen. I’ll point to the next click or draw how it works.")
                            .font(.system(size: 16)).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 308)
                    }
                    Spacer(minLength: 28)
                    VStack(spacing: 13) {
                        Button { model.route = .connect } label: {
                            HStack { Text("Connect a model"); Image(systemName: "arrow.right") }
                        }.buttonStyle(Filled())
                        if model.preferences.onboarded {
                            Button("Back to chat") { model.route = .chat }.buttonStyle(.plain)
                        } else {
                            Label("Use your own key or run locally.", systemImage: "lock")
                                .footnoteStyle()
                        }
                    }
                    .frame(maxWidth: 390).padding(.horizontal, 26).padding(.bottom, 26)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var illustration: some View {
        ZStack {
            RadialGradient(colors: [.ocean.opacity(0.16), .clear], center: .center,
                           startRadius: 20, endRadius: 170)
            Dots(spacing: 15)
                .mask(RadialGradient(colors: [.black, .clear], center: .center,
                                     startRadius: 90, endRadius: 200))
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    ForEach([Color.red, .orange, .green], id: \.self) { color in
                        Circle().fill(color.opacity(0.86)).frame(width: 8, height: 8)
                    }
                    Spacer()
                    Text("Trip notes").font(.rounded(12, .semibold))
                    Spacer()
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.ink).frame(width: 30, height: 30)
                        .overlay(Circle().stroke(Color.ocean, lineWidth: step == 1 ? 2.5 : 0).scaleEffect(1.18))
                }.padding(.horizontal, 12).frame(height: 44)
                Coastline(scale: 0.49).frame(height: 88).clipShape(RoundedRectangle(cornerRadius: 9))
                    .padding(.horizontal, 12)
                HStack {
                    Text("A weekend by the sea").font(.rounded(17, .bold))
                    Spacer()
                    Image(systemName: "bookmark").foregroundStyle(.secondary)
                }.padding(.horizontal, 16).frame(height: 45)
            }
            .frame(width: 288).tile(17).shadow(color: .black.opacity(0.12), radius: 14, y: 9)
            .offset(x: -8, y: 3)
            if step == 1 {
                Text("Share").font(.rounded(13, .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Color.actionBlue, in: Capsule()).offset(x: 109, y: -102)
                    .transition(.scale.combined(with: .opacity))
            } else if step == 2 {
                Label("Copy Link", systemImage: "link").font(.rounded(14, .semibold))
                    .padding(.horizontal, 18).frame(height: 39).tile(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.ocean, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.2), radius: 6, y: 3).offset(x: 68, y: -17)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
            Fin(color: model.preferences.cursorColor.tint)
                .frame(width: step == 0 ? 72 : 48, height: step == 0 ? 72 : 48)
                .rotationEffect(.degrees(step == 0 ? 8 : 0))
                .shadow(color: Color.ocean.opacity(0.23), radius: 7, y: 4)
                .offset(x: step == 1 ? 142 : 104, y: step == 0 ? 76 : step == 1 ? -32 : 16)
        }
        .frame(height: 250)
        .mask(LinearGradient(stops: [
            .init(color: .clear, location: 0), .init(color: .black, location: 0.035),
            .init(color: .black, location: 0.96), .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example trip document. " + instruction)
    }
}

struct SetupStep<Content: View>: View {
    let step: Int
    let title: String
    let detail: String
    let back: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                IconButton("chevron.left", "Back", action: back)
                HStack {
                    Spacer()
                    ForEach(1...3, id: \.self) { index in
                        Capsule().fill(index <= step ? Color.ocean : Color.hairline).frame(width: 23, height: 4)
                    }
                    Spacer()
                }
                .frame(height: 30).overlay(PanelDragArea().help("Drag to move"))
                Text("\(step)/3").font(.rounded(12)).foregroundStyle(.secondary).frame(width: 29)
            }.padding(.horizontal, 16).padding(.vertical, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title).font(.rounded(25, .bold))
                        Text(detail).font(.rounded(14)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    content
                }.padding(.horizontal, 22).padding(.top, 3).padding(.bottom, 24)
            }
        }
    }
}

struct PermissionsList: View {
    @ObservedObject var model: Companion
    var setup = false
    @State private var enabled: Set<Capability> = []
    @State private var requestedScreen = false

    private func refresh() {
        enabled = Set(Capability.allCases.filter(\.granted))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                ForEach(Capability.allCases) { item in
                    if item != .screen { Divider().padding(.leading, 46) }
                    HStack(spacing: 12) {
                        Image(systemName: item.symbol).font(.system(size: 17))
                            .foregroundStyle(Color.ocean).frame(width: 22)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.rawValue).font(.rounded(13, .semibold))
                            Text(item.purpose).footnoteStyle()
                        }
                        Spacer(minLength: 0)
                        if enabled.contains(item) {
                            Button { item.openSettings() } label: {
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(.green)
                            }.buttonStyle(.plain).help("Allowed · Manage in System Settings")
                                .accessibilityLabel(item.rawValue + " allowed")
                        } else {
                            Button("Allow") {
                                if item == .screen { requestedScreen = true }
                                Task {
                                    await item.request()
                                    refresh()
                                }
                            }.buttonStyle(Quiet()).accessibilityLabel("Allow " + item.rawValue)
                        }
                    }.padding(.horizontal, 13).padding(.vertical, 13)
                }
            }.tile()
            if requestedScreen && !enabled.contains(.screen) {
                Text("macOS may need you to quit and reopen Cuefin after enabling Screen Recording.").footnoteStyle()
            }
            if setup {
                Toggle("Share this display when I ask", isOn: Binding(get: {
                    model.preferences.sharing != .off
                }, set: { model.preferences.capture = $0 ? .display : .off }))
                    .disabled(!enabled.contains(.screen) || model.preferences.model.textOnly)
                    .toggleStyle(.switch).font(.rounded(13, .semibold))
                Text("A screenshot goes directly to your selected model with each screen question. You can also choose No screen or Select area in chat.")
                    .footnoteStyle()
                Button("Start using Cuefin") { model.completeSetup() }.buttonStyle(Filled()).padding(.top, 7)
            }
        }
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refresh() }
    }
}
