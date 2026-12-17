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
            if model.review == nil && !model.paused {
                ModePicker(model: model).padding(.horizontal, 16).padding(.bottom, 6)
            }
            ZStack {
                if model.paused {
                    VStack(spacing: 14) {
                        Image(systemName: "pause.circle").font(.system(size: 31)).foregroundStyle(.secondary)
                        Text("Cuefin is paused").font(.rounded(20, .bold))
                        Button("Resume") { model.togglePause() }.buttonStyle(Filled(compact: true))
                    }
                } else if empty {
                    GeometryReader { proxy in
                        ScrollView {
                            Starter(model: model, height: proxy.size.height)
                                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                } else {
                    ConversationView(model: model)
                }
            }
            if let ticket = model.review {
                ActionCard(model: model, ticket: ticket).padding(.horizontal, 15).padding(.bottom, 15)
            } else if !model.paused {
                Composer(model: model).frame(maxWidth: 690)
            }
        }
    }
}

struct Composer: View {
    @ObservedObject var model: Companion
    @FocusState private var focused: Bool
    private var needsScreen: Bool { model.mode == .agent && model.preferences.sharing == .off }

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
                    TextField(model.mode.placeholder,
                              text: $model.compose, axis: .vertical)
                        .textFieldStyle(.plain).font(.system(size: 15))
                        .focused($focused).lineLimit(1...5)
                        .padding(.horizontal, 5).padding(.top, 5)
                        .onKeyPress(.return, phases: .down) { press in
                            if press.modifiers.contains(.shift) { return .ignored }
                            if !needsScreen { model.send(model.compose) }
                            return .handled
                        }
                        .onChange(of: model.focusRequest) { _, _ in focused = true }
                        .onAppear { if model.panelVisible() { focused = true } }
                        .accessibilityLabel("Question")
                    HStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: model.preferences.sharing.icon)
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
                                Text(model.preferences.sharing.rawValue)
                            }
                            .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
                            .tint(model.preferences.sharing == .off ? Color.secondary : Color.ink)
                            .accessibilityLabel("Screen sharing")
                            .accessibilityValue(model.preferences.sharing.rawValue)
                            .disabled(model.isBusy || model.preferences.model.textOnly)
                        }
                        .font(.rounded(13, .semibold))
                        .foregroundStyle(model.preferences.sharing == .off ? Color.secondary : Color.ink)
                        .padding(.leading, 10).padding(.trailing, 6).frame(height: 32)
                        .background((model.preferences.sharing == .off ? Color.primary : .ocean).opacity(0.07),
                                    in: RoundedRectangle(cornerRadius: 10))
                        Spacer(minLength: 0)
                        if model.isBusy {
                            IconButton("stop.fill", "Stop", selected: true, size: 36) { model.cancel() }
                        } else if needsScreen {
                            Label("Choose a screen", systemImage: "arrow.left").font(.rounded(12, .semibold))
                                .foregroundStyle(Color.ink).frame(height: 36)
                        } else if model.compose.trimmed.isEmpty {
                            Button { model.startListening(held: false) } label: {
                                Label("Talk", systemImage: "waveform")
                            }.buttonStyle(Filled(compact: true)).help("Start a voice question")
                        } else {
                            IconButton("mic", "Talk") { model.startListening(held: false) }
                            Button { model.send(model.compose) } label: {
                                Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white).frame(width: 36, height: 36)
                                    .background(Color.actionBlue.gradient, in: Circle())
                            }
                            .buttonStyle(.plain).help("Send · Return").accessibilityLabel("Send question")
                        }
                    }
                }
                .padding(13).tile(19)
                .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .strokeBorder(Color.ocean.opacity(focused ? 0.65 : 0), lineWidth: 1.3))
                .shadow(color: focused ? Color.ocean.opacity(0.09) : .black.opacity(0.05), radius: 9, y: 4)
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
                    Text(model.phase.rawValue).foregroundStyle(Color.ink)
                } else if model.drawing != nil {
                    Button("Clear drawing") { model.clearDrawing() }.buttonStyle(.plain)
                } else {
                    Button { model.preferences.speak = model.preferences.speak == .never ? .voice : .never } label: {
                        Label(model.preferences.speak == .never ? "Muted" : model.preferences.speak == .voice ? "Voice replies" : "Read aloud",
                              systemImage: model.preferences.speak == .never ? "speaker.slash" : "speaker.wave.2")
                    }.buttonStyle(.plain)
                }
            }.font(.rounded(12)).foregroundStyle(.secondary)
                .padding(.leading, 6).padding(.trailing, 20)
        }.padding(.horizontal, 15).padding(.top, 8).padding(.bottom, 14)
    }
}
