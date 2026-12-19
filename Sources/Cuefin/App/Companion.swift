import AppKit
import Combine
import CuefinCore

enum Route { case welcome, connect, access, chat, history, settings }
enum SettingsTab: String, CaseIterable { case general = "General", model = "Model", voice = "Voice", privacy = "Privacy" }

enum Phase: String {
    case ready = "Ready"
    case listening = "Listening"
    case transcribing = "Transcribing"
    case selecting = "Select an area"
    case capturing = "Reading screen"
    case thinking = "Thinking"
    case answering = "Answering"
    case speaking = "Speaking"
    case checking = "Checking target"
    case acting = "Taking one step"
}

struct Drawing {
    let id = UUID()
    let marks: [Mark]
    let areas: [CaptureArea]
    var lesson: LessonFrame? = nil
}

@MainActor
final class Companion: ObservableObject {
    typealias ClientFactory = (ModelConfiguration, String) -> any ModelClient

    @Published var preferences: Preferences {
        didSet {
            if let defaults { preferences.save(to: defaults) }
            if oldValue.shortcut != preferences.shortcut || oldValue.onboarded != preferences.onboarded {
                shortcutChanged?()
            }
            if oldValue.capture != preferences.capture || oldValue.model != preferences.model {
                if review != nil { decline() }
                screenChanged()
            }
        }
    }
    @Published var route: Route
    @Published var tab = SettingsTab.general
    @Published var mode = InteractionMode.guide
    @Published var compose = ""
    @Published var phase = Phase.ready
    @Published var conversation: Conversation
    @Published var chats: [Conversation] = []
    @Published var currentQuestion = ""
    @Published var streaming = ""
    @Published var suggestions: [String] = []
    @Published var floatingSuggestions: UUID?
    @Published var errorMessage: String?
    @Published var notice: String?
    @Published var review: ReviewTicket?
    @Published var drawing: Drawing?
    @Published var lessonHeld = false
    @Published var lessonFinished = false
    @Published var selectedPart: Int?
    // Crops never enter the chat, replay cache or renderer process.
    var lessonPhotos: [Int: CGImage] = [:]
    @Published var caption = ""
    @Published var level = 0.0
    @Published var dictating = false
    @Published var recoveryText = ""
    @Published var pinned = false
    @Published var expanded = false
    @Published var focusRequest = UUID()
    @Published var paused = false

    var isBusy: Bool { phase != .ready }
    var canCancel: Bool { isBusy || review != nil || drawing != nil || !caption.isEmpty || floatingSuggestions != nil }
    var chord: HoldShortcut { paused || !preferences.onboarded ? .off : preferences.shortcut }
    var destination: String { preferences.model.credentialAccount ?? "unconfigured" }
    var availableChats: [Conversation] { chats.filter { $0.destination == destination } }
    var displayText: String { streaming.isEmpty ? (conversation.turns.last?.answer ?? "") : streaming }
    var showPanel: (() -> Void)?
    var hidePanel: (() -> Void)?
    var shortcutChanged: (() -> Void)?
    var suppressHold: (() -> Void)?
    var panelVisible: () -> Bool = { true }
    var resizePanel: (() -> Void)?
    var resetLayout: (() -> Void)?
    var targetApp: () -> TargetApp? = { TargetApp.current }
    var selectAreas: (CaptureMode, CGRect?) throws -> [CaptureArea] = { try DesktopCapture.areas(for: $0, region: $1) }

    let secrets: any SecretStore
    let archive: ChatArchive
    let defaults: UserDefaults?
    let picker = RegionPicker()
    let reader: any ScreenReading
    let actions: any DesktopActing
    let microphone: any Listening
    let narrator: any Narrating
    let makeClient: ClientFactory
    var archiveLocked = false
    var operation: Task<Void, Never>?
    var autoStop: Task<Void, Never>?
    var fade: Task<Void, Never>?
    var generation = UUID()
    private(set) var screenRevision: UInt64 = 0
    var awaitingRelease = false
    var dictationTarget: (app: TargetApp, focus: FieldFocus)?
    var lastDrawings: [UUID: Drawing] = [:]

    init(preferences: Preferences = Preferences.load(), secrets: any SecretStore = KeychainStore(),
         defaults: UserDefaults? = .standard, reader: (any ScreenReading)? = nil,
         actions: (any DesktopActing)? = nil, microphone: (any Listening)? = nil,
         narrator: (any Narrating)? = nil,
         makeClient: @escaping ClientFactory = { DirectModel(configuration: $0, key: $1) }) {
        self.preferences = preferences
        self.secrets = secrets
        self.defaults = defaults
        if defaults == nil {
            // Isolated previews and tests must never modify the user's real history.
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            self.archive = ChatArchive(store: secrets, folder: folder)
        } else {
            self.archive = ChatArchive(store: secrets)
        }
        self.route = preferences.onboarded ? .chat : (preferences.setupNeedsPermissions == true ? .access : .welcome)
        self.conversation = Conversation(destination: preferences.model.credentialAccount ?? "unconfigured")
        self.reader = reader ?? DesktopCapture()
        self.actions = actions ?? MacActions()
        self.microphone = microphone ?? Microphone(secrets: secrets)
        self.narrator = narrator ?? Narrator(secrets: secrets)
        self.makeClient = makeClient
        if preferences.keepChats {
            do { chats = try archive.read() }
            catch { archiveLocked = true; errorMessage = safeMessage(error) }
        }
    }

    func settings(_ page: SettingsTab) {
        if isBusy || review != nil { cancel() }
        tab = page
        route = .settings
        showPanel?()
    }

    func completeSetup() {
        preferences.setupNeedsPermissions = nil
        preferences.onboarded = true
        route = .chat
        focusRequest = UUID()
    }

    /// An explicit menu choice opens the public video in the user's browser.
    /// Keep the current capture choice and leave the question as an editable draft.
    func tryVideoExample(open: (URL) -> Bool) {
        guard preferences.onboarded, !paused, !isBusy, review == nil else { return }
        defer { showPanel?() }
        guard !preferences.model.textOnly else {
            notice = "Choose a vision model in Settings to ask about a video frame."
            return
        }
        guard compose.trimmed.isEmpty, recoveryText.isEmpty else {
            notice = "Finish or clear your current draft before trying the YouTube example."
            return
        }
        guard let url = URL(string: "https://www.youtube.com/watch?v=RrkH0jfX-4Y&t=258s"), open(url) else {
            notice = "Couldn’t open the NASA video in your browser."
            return
        }
        mode = .guide
        route = .chat
        pinned = true
        errorMessage = nil
        compose = "What kind of jet is this, and what is it carrying?"
        notice = "Pause at 4:24. Choose Select area, send your question, then drag around the video, title and description. Cuefin uses a snapshot without video audio."
    }

    func togglePause() {
        cancel()
        paused.toggle()
        shortcutChanged?()
    }

    func setModel(_ config: ModelConfiguration) {
        if config != preferences.model {
            cancel()
            preferences.select(config)
            mode = .guide
            newChat()
        }
    }

    func newChat() {
        cancel()
        conversation = Conversation(destination: destination)
        compose = ""
        suggestions = []
        errorMessage = nil
        notice = nil
        recoveryText = ""
        route = .chat
        focusRequest = UUID()
    }

    func loadChat(_ chat: Conversation) {
        guard chat.destination == destination else { return }
        newChat()
        conversation = chat
    }

    func record(_ question: String, reply: Reply, areas: [CaptureArea], explanation: Explanation? = nil) {
        if conversation.destination != destination { conversation = Conversation(destination: destination) }
        conversation.append(question, reply: reply)
        if let turn = conversation.turns.last {
            if let explanation {
                let first = LessonFrame(turn: turn.id, explanation: explanation, index: 0,
                                        screenRevision: screenRevision, displayID: NSScreen.underPointer?.displayID)
                let relevant = first.anchored ? areas : []
                lastDrawings[turn.id] = Drawing(marks: first.step.marks, areas: relevant, lesson: first)
            } else if !reply.marks.isEmpty {
                lastDrawings[turn.id] = Drawing(marks: reply.marks, areas: areas)
            }
        }
        chats.removeAll { $0.id == conversation.id }
        chats.insert(conversation, at: 0)
        if chats.count > 20 { chats.removeLast(chats.count - 20) }
        let retained = Set(chats.flatMap { $0.turns.map(\.id) })
        lastDrawings = lastDrawings.filter { retained.contains($0.key) }
        saveHistory()
    }

    func removeChat(_ chat: Conversation) {
        if chat.id == conversation.id { newChat() }
        chats.removeAll { $0.id == chat.id }
        for turn in chat.turns { lastDrawings.removeValue(forKey: turn.id) }
        saveHistory()
    }

    func saveHistory() {
        guard preferences.keepChats, !archiveLocked else { return }
        do { try archive.write(chats) }
        catch { errorMessage = safeMessage(error) }
    }

    func setPersistence(_ enabled: Bool) {
        do {
            if enabled {
                guard !archiveLocked else { throw AppIssue("Clear the locked history first, or unlock Keychain and restart.") }
                try archive.write(chats)
            } else { try archive.clear(); archiveLocked = false }
            preferences.keepChats = enabled
        } catch { errorMessage = safeMessage(error) }
    }

    func clearHistory() {
        cancel()
        chats.removeAll()
        lastDrawings.removeAll()
        suggestions = []
        compose = ""
        recoveryText = ""
        conversation = Conversation(destination: destination)
        do { try archive.clear(); archiveLocked = false; notice = "Chat history cleared." }
        catch { errorMessage = safeMessage(error) }
    }

    func forgetEverything() {
        cancel()
        do {
            try archive.clear()
            try secrets.clear()
            preferences = Preferences()
            archiveLocked = false
            chats = []
            lastDrawings = [:]
            newChat()
            route = .welcome
            resetLayout?()
        } catch { errorMessage = safeMessage(error) }
    }

    /// A late model answer must not repaint a target after a scroll or an app switch.
    /// These are event-based invalidations, not continuous observation or tracking.
    func screenChanged() {
        screenRevision &+= 1
        if review == nil { clearDrawing() }
    }

    func clearDrawing() {
        lessonPhotos.removeAll()
        if drawing?.lesson != nil {
            fade?.cancel()
            caption = ""
            lessonHeld = false
            lessonFinished = false
            selectedPart = nil
        }
        if drawing != nil { drawing = nil }
    }

    func replay(_ turn: Exchange) {
        guard !isBusy, review == nil, !paused else { return }
        guard let saved = lastDrawings[turn.id], saved.areas.allSatisfy(\.stillConnected) else {
            notice = "This drawing was made on an earlier display layout. Ask again to refresh it."
            return
        }
        if let lesson = saved.lesson, lesson.anchored, lesson.screenRevision != screenRevision {
            notice = "The screen may have changed. Ask again for fresh highlights."
            return
        }
        clearDrawing()
        drawing = Drawing(marks: saved.marks, areas: saved.areas, lesson: saved.lesson)
        if panelVisible() { showPanel?() }
        if saved.lesson != nil { playSilently() }
        else { expireDisplay() }
    }

    func draftFollowUp(_ text: String, for turn: UUID) {
        guard turn == floatingSuggestions, conversation.turns.last?.id == turn, suggestions.contains(text),
              !isBusy, review == nil, !paused, mode == .guide, compose.isEmpty else { return }
        cancel()
        route = .chat
        compose = text
        showPanel?()
        focusRequest = UUID()
    }

    func expireDisplay() {
        fade?.cancel()
        if let current = drawing?.lesson, current.explanation.illustrated {
            // Keep manipulable models available after narration. A sensitive
            // photo still times out and is never retained for a later replay.
            lessonFinished = true
            if lessonPhotos.isEmpty && !current.anchored { return }
        }
        fade = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(9))
                self?.caption = ""
                self?.floatingSuggestions = nil
                try await Task.sleep(for: .seconds(9))
                if self?.review == nil { self?.clearDrawing() }
            } catch {}
        }
    }

    /// Invalidate the generation before cancellation. Recognizer callbacks and chunks already
    /// queued for the main actor must never leak into a later turn.
    func cancel(suppressShortcut: Bool = true) {
        generation = UUID()
        operation?.cancel()
        operation = nil
        autoStop?.cancel()
        autoStop = nil
        fade?.cancel()
        fade = nil
        picker.cancel()
        microphone.cancel()
        narrator.stop()
        if suppressShortcut { suppressHold?() }
        if !currentQuestion.isEmpty && !dictating && compose.isEmpty && phase != .listening {
            compose = currentQuestion
        }
        review = nil
        floatingSuggestions = nil
        clearDrawing()
        awaitingRelease = false
        dictating = false
        dictationTarget = nil
        currentQuestion = ""
        streaming = ""
        caption = ""
        level = 0
        phase = .ready
    }

    func begin(suppressShortcut: Bool = true) -> UUID {
        cancel(suppressShortcut: suppressShortcut)
        errorMessage = nil
        notice = nil
        recoveryText = ""
        return generation
    }

    func ensureCurrent(_ id: UUID) throws {
        try Task.checkCancellation()
        guard id == generation else { throw CancellationError() }
    }

    func failed(_ error: Error, id: UUID) {
        guard generation == id else { return }
        cancel()
        if !(error is CancellationError) { errorMessage = safeMessage(error) }
        showPanel?()
    }
}
