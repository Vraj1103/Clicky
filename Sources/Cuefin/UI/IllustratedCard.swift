import CuefinCore
import SwiftUI

struct IllustratedCard: View {
    @ObservedObject var model: Companion
    let turn: UUID
    @State private var camera: IllustrationView.Camera?
    @State private var unavailable: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        if let drawing = model.drawing, let frame = drawing.lesson, frame.turn == turn {
            VStack(spacing: 9) {
                header(frame)
                progress(frame)
                illustration(frame, drawing: drawing)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(red: 0.95, green: 0.97, blue: 0.99))
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.hairline))
                if model.preferences.showSubtitles || frame.example {
                    Text(verbatim: frame.step.line)
                        .font(.rounded(15, .medium)).lineSpacing(2)
                        .lineLimit(4).minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity).id(drawing.id)
                }
                controls(frame, id: drawing.id)
            }
            .padding(.horizontal, 14).padding(.top, 11).padding(.bottom, 9)
            .background(Color.panelPaper, in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(Color.hairline))
            .overlay(alignment: .bottomTrailing) {
                PanelResizeHandle().frame(width: 17, height: 17).padding(4)
                    .accessibilityLabel("Resize illustration")
            }
        }
    }

    private func header(_ frame: LessonFrame) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 9) {
                Fin(color: model.preferences.cursorColor.tint).frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    let subtitle = frame.example ? "EXAMPLE" : frame.explanation.matchedLocally == true ? "LOCAL ILLUSTRATION" : "EXPLAIN"
                    Text("CUEFIN   /   \(subtitle)").font(.rounded(9.5, .bold)).tracking(1.1).foregroundStyle(.secondary)
                    Text(verbatim: frame.step.title).font(.rounded(17, .bold)).lineLimit(1).minimumScaleFactor(0.77)
                }
                Spacer(minLength: 0)
            }
            .overlay(PanelDragArea().help("Drag to move the explanation"))
            if frame.step.visual?.rotates == true {
                cameraControls
            }
            IconButton("xmark", "Close explanation") {
                if model.phase == .speaking { model.cancel() } else { model.clearDrawing() }
            }
        }
    }

    private var cameraControls: some View {
        HStack(spacing: 1) {
            IconButton("minus.magnifyingglass", "Zoom out", size: 25) { camera = .init(action: .farther) }
            IconButton("plus.magnifyingglass", "Zoom in", size: 25) { camera = .init(action: .closer) }
            IconButton("viewfinder", "Reset camera", size: 25) { camera = .init(action: .reset) }
        }
    }

    private func progress(_ frame: LessonFrame) -> some View {
        HStack(spacing: 5) {
            ForEach(frame.explanation.steps.indices, id: \.self) { i in
                Button { model.seek(i, for: turn) } label: {
                    Capsule().fill(i <= frame.index ? Color.ocean : Color.secondary.opacity(0.21))
                        .frame(height: 4).padding(.vertical, 3).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(frame.explanation.steps[i].title)
                .accessibilityLabel("Step \(i + 1), \(frame.explanation.steps[i].title)")
            }
        }
    }

    @ViewBuilder
    private func illustration(_ frame: LessonFrame, drawing: Drawing) -> some View {
        if let visual = frame.step.visual, visual.photo != nil {
            if let image = model.lessonPhotos[frame.index] {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
                    .accessibilityLabel("A detail from your shared image")
            } else {
                fallback("Close-up cleared", detail: "Ask again to see a fresh crop.")
            }
        } else if let visual = frame.step.visual, unavailable != drawing.id {
            IllustrationView(id: drawing.id, visual: visual, focus: frame.step.focus, paused: model.lessonHeld,
                             reduced: reduced, camera: camera, pick: { model.choosePart($0, in: drawing.id) },
                             failed: { unavailable = drawing.id })
                .aspectRatio(2, contentMode: .fit)
                .accessibilityLabel(([frame.step.title] + visual.parts).joined(separator: ", "))
        } else if !frame.step.flow.isEmpty {
            HStack(spacing: 6) {
                ForEach(frame.step.flow.indices, id: \.self) { i in
                    if i > 0 { Image(systemName: "arrow.right").font(.caption) }
                    Text(verbatim: frame.step.flow[i]).font(.rounded(13, .semibold))
                        .lineLimit(3).minimumScaleFactor(0.7)
                        .padding(8).background(Color.ocean.opacity(i + 1 == frame.step.focus ? 0.27 : 0.09),
                                               in: RoundedRectangle(cornerRadius: 10))
                }
            }.foregroundStyle(.black).padding(10)
        } else {
            fallback(frame.step.title, detail: drawing.marks.compactMap(\.label).joined(separator: "   ·   "))
        }
    }

    private func fallback(_ title: String, detail: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "pencil.and.outline").font(.title2)
            Text(verbatim: title).font(.rounded(17, .bold))
            if !detail.isEmpty { Text(verbatim: detail).font(.rounded(13)) }
        }.foregroundStyle(Color.black.opacity(0.8)).padding()
    }

    private func controls(_ frame: LessonFrame, id: UUID) -> some View {
        let parts = frame.step.visual?.parts ?? []
        let last = frame.index + 1 == frame.explanation.steps.count
        let icon = model.lessonFinished ? "arrow.counterclockwise" : model.lessonHeld ? "play.fill" : "pause.fill"
        let title = model.lessonFinished ? "Replay" : model.lessonHeld ? "Resume without audio" : "Pause"
        return HStack(spacing: 3) {
            IconButton("chevron.left", "Previous step", size: 26) { model.seek(frame.index - 1, for: turn) }
                .disabled(frame.index == 0)
            IconButton(icon, title, selected: true, size: 30) { model.toggleLesson(for: turn) }
            IconButton("chevron.right", "Next step", size: 26) { model.seek(frame.index + 1, for: turn) }
                .disabled(last)
            Text("\(frame.index + 1) / \(frame.explanation.steps.count)")
                .font(.rounded(12, .semibold)).monospacedDigit().foregroundStyle(.secondary)
            Spacer(minLength: 3)
            if let i = model.selectedPart, parts.indices.contains(i) {
                Button { model.draftPartQuestion(in: id) } label: {
                        Label(model.preferences.onboarded ? "Ask about \(parts[i])" : "Connect to ask", systemImage: "bubble.left")
                        .font(.rounded(12, .bold)).lineLimit(1).minimumScaleFactor(0.76)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Color.ocean.opacity(0.12), in: Capsule())
                }.buttonStyle(.plain).foregroundStyle(Color.ocean)
            } else if frame.step.visual?.rotates == true {
                Text("Drag to rotate").font(.rounded(12)).foregroundStyle(.secondary).lineLimit(1)
            }
            if !parts.isEmpty {
                Menu {
                    ForEach(parts.indices, id: \.self) { i in
                        Button(parts[i]) { model.choosePart(i, in: id) }
                    }
                    if frame.step.visual?.rotates == true {
                        Divider()
                        Button("Turn left") { camera = .init(action: .left) }
                        Button("Turn right") { camera = .init(action: .right) }
                    }
                } label: { Image(systemName: "scope") }
                .menuStyle(.borderlessButton).frame(width: 36)
                .help("Choose a part").accessibilityLabel("Choose a part")
            }
        }.padding(.trailing, 9)
    }
}
