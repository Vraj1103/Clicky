import AppKit
import CuefinCore

/// Session-only presentation state. Never stored in Exchange or sent back as history.
struct LessonFrame {
    let turn: UUID
    let explanation: Explanation
    let index: Int
    let screenRevision: UInt64
    let displayID: CGDirectDisplayID?
    var step: Explanation.Step { explanation.steps[index] }
    var anchored: Bool { explanation.steps.contains { !$0.marks.isEmpty } }
}

extension Companion {
    private func selectStep(_ index: Int, for turn: UUID) {
        guard let current = drawing, let frame = current.lesson, frame.turn == turn,
              frame.explanation.steps.indices.contains(index), frame.index != index,
              current.areas.allSatisfy(\.stillConnected), review == nil, !paused else { return }
        let next = LessonFrame(turn: turn, explanation: frame.explanation, index: index,
                               screenRevision: frame.screenRevision, displayID: frame.displayID)
        drawing = Drawing(marks: next.step.marks, areas: current.areas, lesson: next)
        if preferences.showSubtitles { caption = next.step.line }
    }

    /// Seeking stops autoplay. The existing replay button restarts the entire sequence
    /// without a second request to the model, screen reader, or audio provider.
    func seek(_ index: Int, for turn: UUID) {
        guard !isBusy, review == nil, let frame = drawing?.lesson, frame.turn == turn,
              frame.explanation.steps.indices.contains(index) else { return }
        selectStep(index, for: turn)
        expireDisplay()
    }

    func playSilently() {
        guard let frame = drawing?.lesson else { return }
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
