import SwiftUI
import CuefinCore

struct Welcome: View {
    @ObservedObject var model: Companion
    @State private var pointing = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                welcomeContent
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var welcomeContent: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 22)
            illustration.overlay(PanelDragArea().help("Drag to move"))
            Spacer(minLength: 18)
            VStack(spacing: 12) {
                Text("Hi, I’m Cuefin.").font(.rounded(34, .bold)).tracking(-0.9)
                Text("Ask about anything on your screen. I’ll talk you through it and point to the next click.")
                    .font(.rounded(16, .medium)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 320)
                HStack(spacing: 22) {
                    Button {
                        withAnimation(reduced ? nil : .spring(response: 0.65, dampingFraction: 0.76)) { pointing.toggle() }
                    } label: {
                        Label(pointing ? "Reset demo" : "Try pointing", systemImage: pointing ? "arrow.counterclockwise" : "cursorarrow.rays")
                    }
                    Button { model.showExample(.flight) } label: {
                        Label("Try 3D", systemImage: "rotate.3d")
                    }
                }.buttonStyle(.plain).font(.rounded(14, .semibold)).foregroundStyle(Color.ocean).padding(.top, 6)
            }
            Spacer(minLength: 24)
            VStack(spacing: 13) {
                Button { model.clearDrawing(); model.route = .connect } label: {
                    HStack { Text("Connect a model"); Image(systemName: "arrow.right") }
                }.buttonStyle(Filled())
                Text("No Cuefin account. Bring a key or run locally.").footnoteStyle()
            }
            .padding(.horizontal, 26).padding(.bottom, 25)
        }
    }

    private var illustration: some View {
        ZStack {
            Dots(spacing: 15)
                .mask(RadialGradient(colors: [.black, .black.opacity(0.92), .clear],
                                     center: .center, startRadius: 10, endRadius: 230))
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    ForEach([Color.red, .orange, .green], id: \.self) { color in
                        Circle().fill(color.opacity(0.78)).frame(width: 8, height: 8)
                    }
                    Spacer()
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.ocean).frame(width: 30, height: 30)
                        .overlay(Circle().stroke(Color.ocean, lineWidth: pointing ? 2.2 : 0).scaleEffect(1.16))
                }.padding(.horizontal, 12).frame(height: 40)
                Divider()
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.ocean.opacity(0.13))
                        .overlay(Image(systemName: "photo").font(.system(size: 28)).foregroundStyle(Color.ocean.opacity(0.65)))
                        .frame(width: 75, height: 64)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach([95, 120, 80], id: \.self) { w in
                            Capsule().fill(.secondary.opacity(0.17)).frame(width: CGFloat(w), height: 7)
                        }
                    }
                    Spacer()
                }.padding(14)
            }
            .frame(width: 267).tile(15).shadow(color: .black.opacity(0.09), radius: 12, y: 8)
            .offset(x: -15, y: 4)
            if pointing {
                Text("Share").font(.rounded(13, .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.ocean, in: Capsule()).offset(x: 92, y: -83)
                    .transition(.scale.combined(with: .opacity))
            }
            Fin(color: model.preferences.cursorColor.tint)
                .frame(width: pointing ? 54 : 77, height: pointing ? 54 : 77)
                .rotationEffect(.degrees(pointing ? 0 : 8))
                .shadow(color: Color.ocean.opacity(0.23), radius: 8, y: 5)
                .offset(x: pointing ? 127 : 83, y: pointing ? -6 : 62)
        }
        .frame(height: 230)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pointing ? "Cuefin points to the Share button at the top right." : "Example window with a Share button.")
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
