import AppKit
import CuefinCore

extension Companion {
    func send(_ question: String) {
        let text = question.trimmed
        guard !paused, !text.isEmpty, !isBusy, review == nil, preferences.onboarded else { return }
        let id = begin()
        compose = ""
        route = .chat
        operation = Task { [weak self] in
            guard let self else { return }
            do { try await runTurn(question: text, fromVoice: false, id: id) }
            catch { failed(error, id: id) }
        }
    }

    func runTurn(question: String, fromVoice: Bool, id: UUID, previous: ReviewTicket? = nil) async throws {
        try ensureCurrent(id)
        let settings = preferences
        let interaction: InteractionMode = previous != nil ? .agent : mode
        let spoken = settings.speak == .always || (fromVoice && settings.speak == .voice)
        let goal = previous?.goal ?? question
        let step = (previous?.step ?? 0) + 1
        currentQuestion = question
        suggestions = []
        caption = ""
        streaming = ""
        phase = .thinking
        guard question.count <= 12000, !question.trimmed.isEmpty else { throw CuefinError.invalidInput }
        let config = try settings.model.validated()
        let key = try secrets.credential(config.credentialAccount)
        _ = try Endpoint(config.baseURL).authorizedKey(key)
        if interaction == .agent && settings.sharing == .off {
            throw AppIssue("Agent steps need a current screen. Choose a display or area, or switch to Guide.")
        }

        let areas: [CaptureArea]
        if let previous {
            // A follow-up never widens a reviewed region or silently switches to another display.
            guard targetApp() == previous.app, previous.area.stillConnected else {
                throw AppIssue("The app or display changed. The agent stopped before capturing again.")
            }
            areas = [previous.area]
        } else {
            var region: CGRect?
            if settings.sharing == .region {
                phase = .selecting
                hidePanel?()
                region = try await picker.select()
                try ensureCurrent(id)
                if !fromVoice { showPanel?() }
            }
            areas = try selectAreas(settings.sharing, region)
        }
        let target = interaction == .agent ? targetApp() : nil
        if interaction == .agent, target?.allowed(excluding: settings.excludedBundleIDs) != true {
            throw AppIssue("Leave an eligible target app in front, or switch to Guide. No screen was shared.")
        }
        let focus = target.flatMap { actions.focus(in: $0, excluded: settings.excludedBundleIDs) }
        let capturedAt = ContinuousClock.now
        let captureRevision = screenRevision
        if !areas.isEmpty { phase = .capturing }
        let captures = try await reader.capture(areas, excluding: settings.excludedBundleIDs, sample: interaction == .agent)
        try ensureCurrent(id)
        phase = .thinking
        let prompt: String
        if let previous {
            prompt = """
            The user approved one step (\(previous.action.title)). It was dispatched, but the outcome is uncertain. \
            Inspect the new screenshot, check progress and continue only as necessary. \
            Original user goal: \(String(goal.prefix(10000)))
            """
        } else { prompt = question }
        let input = ModelInput(question: prompt, history: conversation.history(for: destination),
                               images: captures.map(\.image), mode: interaction, instructions: settings.instructions)
        let client = makeClient(config, key)
        var reply = try await client.answer(input) { [weak self] partial in
            // Explain waits for the validated storyboard before starting narration.
            await self?.updateAnswer(partial, spoken: spoken && interaction != .explain, settings: settings, id: id)
        }
        try ensureCurrent(id)
        if settings.snapText && reply.proposal == nil {
            reply.marks = await DesktopCapture.refine(reply.marks, captures: captures)
            try ensureCurrent(id)
        }

        var ticket: ReviewTicket?
        if interaction == .agent, let action = reply.proposal {
            if step > ReviewTicket.stepLimit {
                notice = "Reached the eight-step limit. Ask again to begin another task."
            } else if let target, target == targetApp(), target.allowed(excluding: settings.excludedBundleIDs),
                      let frame = captures.first(where: { $0.area.index == action.screen }),
                      let sample = frame.sample, frame.area.stillConnected {
                let candidate = ReviewTicket(action: action, app: target, area: frame.area, scene: sample,
                                             capturedAt: capturedAt, step: step, goal: goal, focus: focus)
                if candidate.expired {
                    notice = "The screenshot expired before review. Ask again for a fresh step."
                } else if action.type == .key || action.type == .type {
                    if let focus, frame.area.frame.contains(focus.frame),
                       action.type != .type || focus.selection?.length == 0,
                       let current = actions.focus(in: target, excluded: settings.excludedBundleIDs),
                       focus.matches(current) {
                        ticket = candidate
                    } else {
                        notice = "No safe keyboard target. Focus an empty selection inside the shared area, check Accessibility and try again."
                    }
                } else { ticket = candidate }
            } else {
                notice = "No eligible target app. Leave the intended app in front and ask again."
            }
            // Only the native target being confirmed may be highlighted during review.
            reply.marks = ticket?.marker.map { [$0] } ?? []
        }
        var lesson = interaction == .explain && reply.proposal == nil ? reply.explanation : nil
        if interaction == .explain && captureRevision != screenRevision {
            if lesson?.anchored == true { lesson = nil }
            reply.marks = []
        }
        record(question, reply: reply, areas: areas, explanation: lesson)
        currentQuestion = ""
        streaming = ""
        if let turn = conversation.turns.last, areas.allSatisfy(\.stillConnected) {
            if let lesson { preparePhotos(for: lesson, captures: captures) }
            drawing = lastDrawings[turn.id]
        }
        suggestions = settings.showSuggestions && ticket == nil ? reply.suggestions : []
        if settings.showSubtitles { caption = drawing?.lesson?.step.line ?? reply.text }
        if let ticket {
            review = ticket
            route = .chat
            showPanel?()
        }
        if ticket == nil && drawing != nil && panelVisible() { showPanel?() }
        var silent = !spoken
        if spoken {
            phase = .speaking
            do {
                if let lesson = drawing?.lesson {
                    try await narrate(lesson, text: reply.text, settings: settings, id: id)
                } else {
                    try await narrator.finish(reply.text, preferences: settings)
                }
            } catch {
                try ensureCurrent(id)
                narrator.stop()
                silent = true
                errorMessage = safeMessage(error)
                showPanel?()
            }
        }
        try ensureCurrent(id)
        phase = .ready
        if ticket == nil {
            if fromVoice && interaction == .guide && !panelVisible() && compose.isEmpty && !suggestions.isEmpty {
                floatingSuggestions = conversation.turns.last?.id
            }
            if silent, drawing?.lesson != nil { playSilently() }
            else { expireDisplay() }
            if !settings.showSubtitles && !spoken && !panelVisible() { showPanel?() }
        } else {
            expireReview(id: id)
        }
    }

    private func updateAnswer(_ text: String, spoken: Bool, settings: Preferences, id: UUID) {
        guard id == generation, !text.isEmpty, !Task.isCancelled else { return }
        if phase != .answering { phase = .answering }
        streaming = text
        if settings.showSubtitles { caption = text }
        if spoken { narrator.stream(text, preferences: settings) }
    }

    private func expireReview(id: UUID) {
        guard let ticket = review else { return }
        fade?.cancel()
        fade = Task { [weak self] in
            do { try await Task.sleep(until: ticket.capturedAt.advanced(by: .seconds(75)), clock: .continuous) }
            catch { return }
            if self?.generation == id && self?.review?.id == ticket.id {
                self?.decline()
                self?.notice = "Step expired. Ask again to review a fresh screenshot."
            }
        }
    }

    func decline() {
        guard review != nil else { return }
        cancel()
        notice = "Step declined. No action taken."
    }

    func approve(_ ticket: ReviewTicket) {
        guard review?.id == ticket.id, !isBusy, mode == .agent, !paused else { return }
        // Consume the exact ticket synchronously. A double-click cannot queue a second action.
        let id = begin()
        phase = .checking
        hidePanel?()
        let excluded = preferences.excludedBundleIDs
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: .milliseconds(220))
                try ensureCurrent(id)
                guard !ticket.expired, ticket.area.stillConnected, targetApp() == ticket.app,
                      ticket.app.allowed(excluding: excluded) else {
                    throw AppIssue("This step is stale. No action taken. Ask again in the intended app.")
                }
                let check = try await reader.capture([ticket.area], excluding: excluded, sample: true)
                try ensureCurrent(id)
                guard !ticket.expired, ticket.area.stillConnected,
                      let sample = check.first?.sample, ticket.scene.resembles(sample, near: ticket.action.location),
                      targetApp() == ticket.app else {
                    throw AppIssue("The screen changed. No action taken. Ask for a fresh step.")
                }
                phase = .acting
                try actions.perform(ticket, excluded: excluded)
                try await Task.sleep(for: .milliseconds(650))
                try ensureCurrent(id)
                if ticket.step >= ReviewTicket.stepLimit {
                    phase = .ready
                    notice = "Eight steps dispatched. Check the result before starting another task."
                    showPanel?()
                    return
                }
                try await runTurn(question: "Check the result and continue.", fromVoice: false, id: id, previous: ticket)
                try ensureCurrent(id)
                showPanel?()
            } catch { failed(error, id: id) }
        }
    }
}
