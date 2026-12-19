import SwiftUI
import CuefinCore

struct Panel: View {
    @ObservedObject var model: Companion

    var body: some View {
        VStack(spacing: 0) {
            if let message = model.errorMessage {
                Banner(message: message, error: true) { model.errorMessage = nil }
            } else if let message = model.notice {
                Banner(message: message, error: false) { model.notice = nil }
            }
            switch model.route {
            case .welcome:
                Welcome(model: model)
            case .connect:
                SetupStep(step: 2, title: "Choose your model", detail: "Use a provider key or a local server.",
                          back: { model.route = .welcome }) {
                    ModelForm(model: model, setup: true)
                }
            case .access:
                SetupStep(step: 3, title: "You decide what I see", detail: "Each permission is optional. Start with typed chat and enable features when you’re ready.",
                          back: { model.route = .connect }) {
                    PermissionsList(model: model, setup: true)
                }
            case .chat:
                ChatView(model: model)
            case .history:
                HistoryView(model: model)
            case .settings:
                SettingsView(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.panelPaper)
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(Color.hairline))
        .overlay(alignment: .top) {
            Capsule().fill(Color.secondary.opacity(0.25)).frame(width: 34, height: 3)
                .frame(maxWidth: .infinity).frame(height: 12)
                .overlay(PanelDragArea().help("Drag to move · Double-click to expand or restore"))
                .padding(.horizontal, 24).padding(.top, 2)
        }
        .overlay(alignment: .bottomTrailing) {
            PanelResizeHandle().frame(width: 18, height: 18)
                .help("Drag to resize").padding(7)
        }
        .tint(Color.ocean)
        .onExitCommand {
            if model.canCancel { model.cancel() }
            else if model.route == .settings || model.route == .history { model.route = .chat }
            else { model.hidePanel?() }
        }
    }
}

struct Banner: View {
    let message: String
    let error: Bool
    let dismiss: () -> Void
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: error ? "exclamationmark.circle.fill" : "info.circle.fill")
                .font(.system(size: 16)).foregroundStyle(error ? Color.orange : Color.ocean)
            Text(message).font(.rounded(12)).lineLimit(5).fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Spacer(minLength: 0)
            IconButton("xmark", "Dismiss", size: 23, action: dismiss)
        }.padding(.horizontal, 16).padding(.vertical, 11)
            .background((error ? Color.orange : Color.ocean).opacity(0.09))
    }
}

struct ChatHeader: View {
    @ObservedObject var model: Companion
    var body: some View {
        HStack(spacing: 3) {
            HStack(spacing: 3) {
                Fin(color: model.preferences.cursorColor.tint, edged: false).frame(width: 28, height: 28)
                Text("Cuefin").font(.rounded(18, .bold)).tracking(-0.4)
                Spacer(minLength: 4)
            }
            .frame(height: 32)
            .overlay(PanelDragArea().help("Drag to move · Double-click to expand or restore"))
            Group {
                IconButton("plus", "New chat") { model.newChat() }
                IconButton("clock.arrow.circlepath", "History") { model.route = .history }
                IconButton("gearshape", "Settings") { model.settings(.general) }
            }.disabled(model.isBusy || model.review != nil)
            Divider().frame(height: 14).padding(.horizontal, 4)
            IconButton(model.pinned ? "pin.fill" : "pin", "Keep open", selected: model.pinned) { model.pinned.toggle() }
            IconButton(model.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                       model.expanded ? "Restore chat size" : "Expand chat") {
                model.resizePanel?()
            }
            IconButton("xmark", "Close panel") { model.hidePanel?() }
        }.padding(.horizontal, 15).padding(.vertical, 12)
    }
}

struct ChatView: View {
    @ObservedObject var model: Companion

    private var empty: Bool {
        model.conversation.turns.isEmpty && model.currentQuestion.isEmpty && !model.isBusy && model.recoveryText.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            ChatHeader(model: model)
            Divider().opacity(0.5)
            ZStack {
                Dots().opacity(empty ? 0.72 : 0.28)
                if model.paused {
                    VStack(spacing: 14) {
                        Image(systemName: "pause.circle").font(.system(size: 31)).foregroundStyle(.secondary)
                        Text("Cuefin is paused").font(.rounded(20, .bold))
                        Button("Resume") { model.togglePause() }.buttonStyle(Filled(compact: true))
                    }
                } else if empty {
                    ScrollView {
                        Starter(model: model).frame(maxWidth: 420)
                            .padding(.horizontal, 20).padding(.top, model.expanded ? 48 : 25).padding(.bottom, 16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                } else {
                    ConversationView(model: model)
                }
            }
            if let ticket = model.review {
                ActionCard(model: model, ticket: ticket).padding(.horizontal, 15).padding(.bottom, 15)
            } else if !model.paused {
                Composer(model: model)
            }
        }
    }
}

struct Starter: View {
    @ObservedObject var model: Companion
    private var screenOff: Bool { model.preferences.sharing == .off }
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Color.ocean.opacity(0.06)).frame(width: 92, height: 92)
                Circle().fill(Color.ocean.opacity(0.07)).frame(width: 70, height: 70)
                Fin(color: model.preferences.cursorColor.tint).frame(width: 54, height: 54)
                    .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                    .rotationEffect(.degrees(7))
                Image(systemName: "sparkle").font(.system(size: 16)).foregroundStyle(Color.ocean)
                    .offset(x: 36, y: -28)
            }
            Text(model.mode == .agent ? "What should we do?" : "What can I help with?")
                .font(.rounded(23, .bold)).tracking(-0.5)
            if model.mode == .agent {
                Text("I’ll propose one step at a time. You approve each action before it runs.")
                    .multilineTextAlignment(.center).footnoteStyle().frame(maxWidth: 285)
            } else if model.mode == .explain {
                Text("Ask how something works. Explore sketches and 3D models, even with No screen.")
                    .multilineTextAlignment(.center).footnoteStyle().frame(maxWidth: 285)
            } else if model.chord != .off {
                HStack(spacing: 5) {
                    Text("Hold")
                    ForEach(model.chord.rawValue.split(separator: " ").map(String.init), id: \.self) { key in Keycap(key) }
                    Text("to talk, or type below.")
                }.font(.rounded(13)).foregroundStyle(.secondary)
            } else {
                Text("Tap the microphone or type a question.").footnoteStyle()
            }
            VStack(spacing: 8) {
                if model.mode == .explain {
                    ShortcutRow(icon: "rotate.3d", title: "Try a 3D flight example") {
                        model.showExample(.flight)
                    }
                } else if model.mode != .agent {
                    ShortcutRow(icon: "rectangle.3.group", title: "Explain with a diagram") {
                        model.mode = .explain
                        if model.compose.isEmpty { model.compose = "Explain how " }
                        model.focusRequest = UUID()
                    }
                }
                if screenOff && !model.preferences.model.textOnly {
                    ShortcutRow(icon: "display", title: "Share my screen when I ask") {
                        if Capability.screen.granted { model.preferences.capture = .display }
                        else { model.settings(.privacy) }
                    }
                }
                if !screenOff {
                    ShortcutRow(icon: "viewfinder", title: "Explain what’s on my screen") {
                        model.mode = .explain
                        model.send("Explain what’s on my screen.")
                    }
                }
                ShortcutRow(icon: "cursorarrow.rays", title: "Walk me through a task") {
                    model.compose = "Walk me through how to "
                    model.focusRequest = UUID()
                }
                ShortcutRow(icon: "command", title: "Find a keyboard shortcut") {
                    model.compose = "What’s the Mac shortcut for "
                    model.focusRequest = UUID()
                }
            }.padding(.top, 13).frame(maxWidth: 336)
        }
    }
}

struct ShortcutRow: View {
    let icon: String
    let title: String
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 21).foregroundStyle(Color.ocean)
                Text(title).font(.rounded(13, .medium))
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .medium)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 13).frame(height: 42).tile(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.ocean.opacity(hover ? 0.5 : 0)))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
    }
}

struct Composer: View {
    @ObservedObject var model: Companion
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 10) {
            if model.phase == .listening || model.phase == .transcribing {
                HStack(spacing: 10) {
                    AudioMeter(level: model.level)
                    Text(model.dictating ? "Dictating" : model.phase.rawValue).font(.rounded(14, .semibold))
                    Spacer()
                    IconButton("xmark", "Discard recording") { model.cancel() }
                    if model.phase == .listening {
                        Button(model.dictating ? "Insert" : "Send") { model.finishListening() }
                            .buttonStyle(Filled(compact: true))
                    }
                }.padding(.horizontal, 12).frame(height: 66).tile(18)
            } else {
                VStack(spacing: 10) {
                    TextField(model.mode == .agent ? "Describe a task…" : "Ask Cuefin…",
                              text: $model.compose, axis: .vertical)
                        .textFieldStyle(.plain).font(.system(size: 15))
                        .focused($focused).lineLimit(1...5)
                        .padding(.horizontal, 5).padding(.top, 5)
                        .onKeyPress(.return, phases: .down) { press in
                            if press.modifiers.contains(.shift) { return .ignored }
                            model.send(model.compose)
                            return .handled
                        }
                        .onChange(of: model.focusRequest) { _, _ in focused = true }
                        .onAppear { if model.panelVisible() { focused = true } }
                        .accessibilityLabel("Question")
                    HStack(spacing: 6) {
                        Menu {
                            ForEach(InteractionMode.allCases, id: \.self) { mode in
                                Button(mode.rawValue.capitalized) { model.mode = mode }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: model.mode == .explain ? "rectangle.3.group" :
                                      model.mode == .guide ? "cursorarrow" : "hand.tap")
                                Text(model.mode.rawValue.capitalized)
                                Image(systemName: "chevron.down").font(.system(size: 9))
                            }.font(.rounded(12, .semibold)).padding(.horizontal, 10).frame(height: 29)
                                .background(Color.ocean.opacity(0.09), in: Capsule())
                        }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().disabled(model.isBusy)
                        Menu {
                            ForEach(CaptureMode.allCases, id: \.self) { option in
                                Button {
                                    guard option == .off || Capability.screen.granted else {
                                        model.settings(.privacy)
                                        return
                                    }
                                    model.preferences.capture = option
                                } label: {
                                    Label(option.rawValue, systemImage: model.preferences.sharing == option ? "checkmark" : option.icon)
                                }
                            }
                        } label: {
                            Label(model.preferences.sharing.rawValue, systemImage: model.preferences.sharing.icon)
                                .font(.rounded(12, .medium))
                                .foregroundStyle(model.preferences.sharing == .off ? Color.secondary : Color.ocean)
                        }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .disabled(model.isBusy || model.preferences.model.textOnly)
                        Spacer(minLength: 0)
                        if model.isBusy {
                            IconButton("stop.fill", "Stop", selected: true, size: 34) { model.cancel() }
                        } else {
                            IconButton("mic", "Talk") { model.startListening(held: false) }
                            Button { model.send(model.compose) } label: {
                                Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white).frame(width: 33, height: 33)
                                    .background(Color.ocean.opacity(model.compose.trimmed.isEmpty ? 0.42 : 1), in: Circle())
                            }
                            .buttonStyle(.plain).disabled(model.compose.trimmed.isEmpty)
                            .help("Send").accessibilityLabel("Send question")
                        }
                    }
                }
                .padding(11).tile(17)
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(Color.ocean.opacity(focused ? 0.48 : 0)))
                .shadow(color: .black.opacity(0.035), radius: 5, y: 2)
            }
            HStack(spacing: 5) {
                Button { model.settings(.model) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "cpu")
                        Text(model.preferences.model.model).lineLimit(1).truncationMode(.middle)
                        Image(systemName: "chevron.down").font(.system(size: 9))
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(model.isBusy)
                Spacer()
                if model.isBusy {
                    Text(model.phase.rawValue).foregroundStyle(Color.ocean)
                } else if model.drawing != nil {
                    Button("Clear drawing") { model.clearDrawing() }.buttonStyle(.plain)
                } else {
                    Button { model.preferences.speak = model.preferences.speak == .never ? .voice : .never } label: {
                        Label(model.preferences.speak == .never ? "Muted" : model.preferences.speak == .voice ? "Voice replies" : "Read aloud",
                              systemImage: model.preferences.speak == .never ? "speaker.slash" : "speaker.wave.2")
                    }.buttonStyle(.plain)
                }
            }.font(.rounded(11.5)).foregroundStyle(.secondary)
                .padding(.leading, 6).padding(.trailing, 14)
        }.padding(.horizontal, 15).padding(.top, 8).padding(.bottom, 14)
    }
}
