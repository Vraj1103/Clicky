import AppKit
import CuefinCore
import ImageIO

/// Session-only presentation state. Never stored in Exchange or sent back as history.
struct LessonFrame {
    let turn: UUID
    let explanation: Explanation
    let index: Int
    let screenRevision: UInt64
    let displayID: CGDirectDisplayID?
    var example = false
    var step: Explanation.Step { explanation.steps[index] }
    var anchored: Bool { !example && explanation.anchored }
}

extension Companion {
    private func selectStep(_ index: Int, for turn: UUID) {
        guard let current = drawing, let frame = current.lesson, frame.turn == turn,
              frame.explanation.steps.indices.contains(index), frame.index != index,
              current.areas.allSatisfy(\.stillConnected), review == nil, !paused else { return }
        let next = LessonFrame(turn: turn, explanation: frame.explanation, index: index,
                               screenRevision: frame.screenRevision, displayID: frame.displayID, example: frame.example)
        selectedPart = nil
        drawing = Drawing(marks: next.step.marks, areas: current.areas, lesson: next)
        if preferences.showSubtitles { caption = next.step.line }
    }

    /// Seeking stops autoplay. The existing replay button restarts the entire sequence
    /// without a second request to the model, screen reader, or audio provider.
    func seek(_ index: Int, for turn: UUID) {
        guard (!isBusy || phase == .speaking), review == nil, let frame = drawing?.lesson, frame.turn == turn,
              frame.explanation.steps.indices.contains(index) else { return }
        holdLesson(for: turn)
        selectStep(index, for: turn)
        if !frame.explanation.illustrated { expireDisplay() }
    }

    func playSilently() {
        guard let frame = drawing?.lesson else { return }
        lessonHeld = false
        lessonFinished = false
        selectedPart = nil
        caption = preferences.showSubtitles ? frame.step.line : ""
        let id = generation
        fade?.cancel()
        fade = Task { [weak self] in
            for index in frame.explanation.steps.indices.dropFirst(frame.index + 1) {
                do { try await Task.sleep(for: .seconds(frame.explanation.steps[index - 1].dwell)) }
                catch { return }
                guard let self, self.generation == id, !Task.isCancelled,
                      self.drawing?.lesson?.turn == frame.turn else { return }
                self.selectStep(index, for: frame.turn)
            }
            self?.expireDisplay()
        }
    }

    /// Taking manual control stops narration and any pending speech callback.
    /// Resume always uses local timing, without another synthesis request.
    func holdLesson(for turn: UUID) {
        guard let frame = drawing?.lesson, frame.turn == turn, !paused, review == nil,
              phase == .ready || phase == .speaking else { return }
        if phase == .speaking {
            generation = UUID()
            operation?.cancel()
            operation = nil
            narrator.stop()
            phase = .ready
        }
        fade?.cancel()
        lessonHeld = true
        lessonFinished = false
    }

    func toggleLesson(for turn: UUID) {
        guard let frame = drawing?.lesson, frame.turn == turn else { return }
        if lessonHeld || lessonFinished {
            if lessonFinished { selectStep(0, for: turn) }
            playSilently()
        } else {
            holdLesson(for: turn)
        }
    }

    func choosePart(_ part: Int, in id: UUID) {
        guard let drawing, drawing.id == id, let frame = drawing.lesson,
              frame.step.visual?.parts.indices.contains(part) == true else { return }
        holdLesson(for: frame.turn)
        selectedPart = part
    }

    func draftPartQuestion(in id: UUID) {
        guard let drawing, drawing.id == id, let frame = drawing.lesson,
              let parts = frame.step.visual?.parts, let index = selectedPart, parts.indices.contains(index),
              !paused, !isBusy, review == nil else { return }
        guard preferences.onboarded else { showPanel?(); return }
        guard compose.trimmed.isEmpty, recoveryText.isEmpty else {
            notice = "Finish your draft before starting a question about this part."
            route = .chat
            showPanel?()
            return
        }
        let subject = frame.step.visual?.scene?.subject ?? frame.step.title
        mode = .explain
        route = .chat
        compose = "How does “\(parts[index])” work in \(subject)?"
        showPanel?()
        focusRequest = UUID()
    }

    func preparePhotos(for lesson: Explanation, captures: [FrameCapture]) {
        preparePhotos(for: lesson, images: captures.map(\.image))
    }

    func preparePhotos(for lesson: Explanation, images: [ScreenImage]) {
        lessonPhotos.removeAll()
        for (index, step) in lesson.steps.enumerated() {
            guard let detail = step.visual?.photo,
                  let jpeg = images.first(where: { $0.index == detail.screen })?.jpeg,
                  let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
                  let original = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            let size = CGSize(width: original.width, height: original.height)
            guard let region = original.cropping(to: detail.crop(in: size)) else { continue }
            // CGImage.cropping can retain its entire parent. Redraw into a
            // separate small buffer to release everything outside the crop.
            let scale = min(1, 1120 / Double(region.width), 560 / Double(region.height))
            let w = max(1, Int(Double(region.width) * scale)), h = max(1, Int(Double(region.height) * scale))
            guard let copy = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { continue }
            copy.interpolationQuality = .high
            copy.draw(region, in: CGRect(x: 0, y: 0, width: w, height: h))
            lessonPhotos[index] = copy.makeImage()
        }
    }

    func narrate(_ frame: LessonFrame, text: String, settings: Preferences, id: UUID) async throws {
        if settings.activeAudio != nil {
            // One visible-answer synthesis request, even with five steps.
            try await narrator.finish(text, preferences: settings) { fraction in
                guard generation == id, !Task.isCancelled else { return }
                selectStep(frame.explanation.stepIndex(at: fraction), for: frame.turn)
            }
        } else {
            // With local speech, use actual utterance boundaries, not guessed durations.
            for (index, step) in frame.explanation.steps.enumerated() {
                try ensureCurrent(id)
                selectStep(index, for: frame.turn)
                try await narrator.finish(step.line, preferences: settings)
            }
        }
    }
}
