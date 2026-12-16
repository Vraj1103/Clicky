import AppKit
import CuefinCore

extension Companion {
    func startListening(dictation: Bool = false, held: Bool = true) {
        guard !paused, preferences.onboarded, phase != .listening, review == nil else { return }
        if route != .chat { route = .chat }
        let target = targetApp()
        let id = begin(suppressShortcut: !held)
        awaitingRelease = held
        dictating = dictation
        if dictation, let target, let focus = actions.focus(in: target, excluded: preferences.excludedBundleIDs) {
            dictationTarget = (target, focus)
        }
        phase = .listening
        do {
            try microphone.start(preferences: preferences, level: { [weak self] value in
                guard let self, self.generation == id, self.phase == .listening else { return }
                self.level = value
            }, transcript: { [weak self] text in
                guard let self, self.generation == id else { return }
                self.currentQuestion = text
            }, failure: { [weak self] error in
                self?.failed(error, id: id)
            })
            autoStop = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(55)) } catch { return }
                if self?.generation == id { self?.finishListening() }
            }
        } catch { failed(error, id: id) }
    }

    func finishListening() {
        guard phase == .listening else { return }
        autoStop?.cancel()
        autoStop = nil
        level = 0
        awaitingRelease = false
        phase = .transcribing
        let id = generation
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                let text = try await microphone.finish()
                try ensureCurrent(id)
                currentQuestion = ""
                if dictating {
                    defer {
                        dictating = false
                        dictationTarget = nil
                        phase = .ready
                    }
                    do {
                        guard let target = dictationTarget else {
                            throw AppIssue("Select a supported text field and allow Accessibility in Privacy. You can copy your words below.")
                        }
                        try actions.insert(text, into: target.app, focus: target.focus, excluded: preferences.excludedBundleIDs)
                        caption = "Dictation inserted"
                        expireDisplay()
                    } catch {
                        recoveryText = text
                        errorMessage = safeMessage(error)
                        showPanel?()
                    }
                } else {
                    try await runTurn(question: text, fromVoice: true, id: id)
                }
            } catch { failed(error, id: id) }
        }
    }

    func readAloud(_ text: String) {
        guard !text.trimmed.isEmpty, review == nil else { return }
        let id = begin()
        phase = .speaking
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                try await narrator.finish(text, preferences: preferences)
                try ensureCurrent(id)
                phase = .ready
            } catch { failed(error, id: id) }
        }
    }
}
