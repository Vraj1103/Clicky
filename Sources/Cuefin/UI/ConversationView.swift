import CuefinCore
import SwiftUI
import UniformTypeIdentifiers

enum UserExport {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @MainActor static func save(_ text: String, title: String) throws {
        let dialog = NSSavePanel()
        dialog.title = "Export as Markdown"
        dialog.nameFieldStringValue = title + ".md"
        dialog.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        dialog.canCreateDirectories = true
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        do { try text.write(to: url, atomically: true, encoding: .utf8) }
        catch { throw AppIssue("Couldn’t save that file. Choose another location.") }
    }
}

struct ConversationView: View {
    @ObservedObject var model: Companion
    @State private var follow = true

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(model.conversation.turns) { turn in
                        UserBubble(message: turn.question)
                        AnswerCard(model: model, turn: turn)
                    }
                    if !model.currentQuestion.isEmpty { UserBubble(message: model.currentQuestion) }
                    if !model.streaming.isEmpty {
                        Text(model.streaming)
                            .font(.system(size: 15)).lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if model.isBusy && model.phase != .listening && model.phase != .speaking {
                        HStack(spacing: 9) {
                            ProgressView().controlSize(.small)
                            Text(model.phase.rawValue).font(.rounded(13, .medium)).foregroundStyle(.secondary)
                        }
                    }
                    if !model.recoveryText.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Dictated text").font(.rounded(13, .semibold))
                            Text(model.recoveryText).textSelection(.enabled)
                            Button("Copy text") { UserExport.copy(model.recoveryText) }.buttonStyle(Quiet())
                        }.padding(13).tile()
                    }
                    if !model.isBusy && model.review == nil && !model.suggestions.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Follow up").font(.rounded(12, .semibold)).foregroundStyle(.secondary)
                            ForEach(Array(model.suggestions.enumerated()), id: \.offset) { _, suggestion in
                                Button { model.prepareDraft(suggestion) } label: {
                                    HStack(spacing: 9) {
                                        Text(suggestion).font(.system(size: 13, weight: .medium))
                                            .multilineTextAlignment(.leading).lineLimit(2)
                                        Image(systemName: "arrow.up.right").font(.system(size: 11)).foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 9).padding(.horizontal, 12).tile(12)
                                }.buttonStyle(.plain).disabled(!model.compose.trimmed.isEmpty)
                                    .accessibilityHint("Draft this follow-up")
                                    .help(model.compose.trimmed.isEmpty ? "Draft a follow-up" : "Finish or clear your draft first.")
                            }
                        }
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .frame(maxWidth: 650, alignment: .leading).padding(.horizontal, 21).padding(.vertical, 17)
            }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: model.currentQuestion) { _, _ in if !model.currentQuestion.isEmpty { follow = true; proxy.scrollTo("end", anchor: .bottom) } }
            .onChange(of: model.streaming) { _, _ in if follow { proxy.scrollTo("end", anchor: .bottom) } }
            .onChange(of: model.conversation.turns.count) { _, _ in if follow { proxy.scrollTo("end", anchor: .bottom) } }
            .onChange(of: model.phase) { _, phase in if follow && phase == .ready { proxy.scrollTo("end", anchor: .bottom) } }
            .onReceive(NotificationCenter.default.publisher(for: NSScrollView.willStartLiveScrollNotification)) { _ in follow = false }
        }
    }
}

private struct UserBubble: View {
    let message: String
    var body: some View {
        HStack {
            Spacer(minLength: 36)
            Text(message).font(.system(size: 14)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled).padding(.horizontal, 14).padding(.vertical, 10)
                .foregroundStyle(.white)
                .background(Color.actionBlue.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

private struct AnswerCard: View {
    @ObservedObject var model: Companion
    let turn: Exchange
    @State private var copied = false

    private var styledText: AttributedString {
        // Allow basic emphasis and code. Links from the model are never opened automatically.
        if var formatted = try? AttributedString(markdown: turn.answer,
                 options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            formatted.link = nil
            return formatted
        }
        return AttributedString(turn.answer)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Fin(color: model.preferences.cursorColor.tint, edged: false).frame(width: 22, height: 22)
                Text("Cuefin").font(.rounded(14, .bold))
            }
            if let lesson = model.lastDrawings[turn.id]?.lesson {
                LessonSteps(model: model, turn: turn, explanation: lesson.explanation)
            } else {
                Text(styledText).font(.system(size: 15)).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            HStack(spacing: 2) {
                IconButton(copied ? "checkmark" : "doc.on.doc", "Copy answer") {
                    UserExport.copy(turn.answer)
                    copied = true
                }.task(id: copied) {
                    if copied { try? await Task.sleep(for: .seconds(2)); copied = false }
                }
                IconButton("speaker.wave.2", "Read aloud") { model.readAloud(turn.answer) }
                    .disabled(model.isBusy || model.review != nil)
                IconButton("square.and.arrow.down", "Save answer") {
                    do { try UserExport.save(turn.answer, title: "Cuefin answer") }
                    catch { model.errorMessage = safeMessage(error) }
                }
                if let saved = model.lastDrawings[turn.id] {
                    Spacer()
                    Button { model.replay(turn) } label: {
                        Label(saved.lesson == nil ? "Show drawing" : "Replay visuals",
                              systemImage: saved.lesson == nil ? "scribble.variable" : "arrow.counterclockwise")
                            .font(.rounded(12, .semibold)).foregroundStyle(Color.ink)
                            .padding(.horizontal, 10).frame(height: 29)
                            .background(Color.ocean.opacity(0.09), in: Capsule())
                    }.buttonStyle(.plain).disabled(model.isBusy || model.review != nil)
                }
            }.padding(.leading, -6)
        }
    }
}

/// Keep the explanation readable after its click-through desktop overlay fades.
private struct LessonSteps: View {
    @ObservedObject var model: Companion
    let turn: Exchange
    let explanation: Explanation

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(explanation.steps.indices, id: \.self) { index in
                let step = explanation.steps[index]
                let frame = model.drawing?.lesson
                let active = frame?.turn == turn.id && frame?.index == index
                HStack(alignment: .top, spacing: 10) {
                    Button {
                        if frame?.turn != turn.id { model.replay(turn) }
                        model.seek(index, for: turn.id)
                    } label: {
                        Text("\(index + 1)").font(.rounded(13, .bold))
                            .foregroundStyle(active ? Color.white : Color.ink)
                            .frame(width: 28, height: 28)
                            .background(active ? Color.actionBlue : Color.ocean.opacity(0.10), in: Circle())
                    }.buttonStyle(.plain).disabled(model.isBusy || model.review != nil)
                        .accessibilityLabel("Show step \(index + 1), \(step.title)")
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .help("Show this step")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: step.title).font(.rounded(14, .bold))
                        Text(verbatim: step.line).font(.system(size: 14)).lineSpacing(2)
                    }
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(11)
                .background(Color.ocean.opacity(active ? 0.085 : 0), in: RoundedRectangle(cornerRadius: 12))
            }
        }.padding(3).tile()
    }
}

struct ActionCard: View {
    @ObservedObject var model: Companion
    let ticket: ReviewTicket
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("Review step \(ticket.step) of \(ReviewTicket.stepLimit)", systemImage: "hand.raised.fill")
                    .font(.rounded(12, .bold)).padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Color.orange.opacity(0.16), in: Capsule())
                Spacer()
                Text(ticket.app.name).font(.rounded(12, .bold)).lineLimit(1)
            }
            Text(ticket.action.title).font(.rounded(16, .bold))
            if let text = ticket.action.text {
                ScrollView {
                    Text(verbatim: text).font(.system(size: 13, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }.frame(maxHeight: 90).padding(8).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            } else if let p = ticket.action.location {
                let target = ticket.area.canvas.desktopPoint(p)
                Text("Display \(ticket.area.index) · \(Int(target.x - ticket.area.display.minX)), \(Int(ticket.area.display.maxY - target.y)) pt from top left")
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
            }
            Text(ticket.step == ReviewTicket.stepLimit
                 ? "Approval runs this final step and stops. Check the target first."
                 : "Approval runs only this step, then shares a fresh screenshot of this area with your model. Check the target first.")
                .footnoteStyle()
            HStack {
                Button("Decline") { model.decline() }.buttonStyle(Quiet())
                Button("Approve & continue") { model.approve(ticket) }
                    .buttonStyle(Filled()).disabled(model.isBusy)
            }
        }.padding(14).tile()
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orange.opacity(0.55)))
    }
}

struct HistoryView: View {
    @ObservedObject var model: Companion
    @State private var search = ""

    private var filtered: [Conversation] {
        guard !search.trimmed.isEmpty else { return model.availableChats }
        return model.availableChats.filter { chat in
            chat.turns.contains { $0.question.localizedCaseInsensitiveContains(search)
                || $0.answer.localizedCaseInsensitiveContains(search) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                IconButton("chevron.left", "Back") { model.route = .chat }
                Text("Chats").font(.rounded(20, .bold)).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(PanelDragArea().help("Drag to move"))
                Button("New chat") { model.newChat() }.buttonStyle(Filled(compact: true))
            }
            TextField("Search this provider’s chats", text: $search).field()
            Text(model.preferences.keepChats ? "Encrypted on this Mac · Current endpoint only" : "In memory until quit · Current endpoint only")
                .footnoteStyle()
            if filtered.isEmpty {
                Spacer()
                Text(search.trimmed.isEmpty ? "No chats yet" : "No matching chats")
                    .font(.rounded(16, .medium)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(filtered) { chat in
                            HStack(spacing: 3) {
                                Button { model.loadChat(chat) } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(chat.title).font(.rounded(14, .semibold)).lineLimit(1)
                                        Text(chat.updatedAt.formatted(date: .abbreviated, time: .shortened)).footnoteStyle()
                                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                IconButton("square.and.arrow.down", "Export chat") {
                                    do { try UserExport.save(chat.markdown, title: "Cuefin chat") }
                                    catch { model.errorMessage = safeMessage(error) }
                                }
                                Menu {
                                    Button("Delete chat", role: .destructive) { model.removeChat(chat) }
                                } label: {
                                    Image(systemName: "ellipsis").frame(width: 24, height: 24)
                                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                            }.padding(13).tile(14).padding(1)
                        }
                    }
                }
            }
        }.padding(18)
    }
}
