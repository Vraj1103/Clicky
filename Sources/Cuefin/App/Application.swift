import AppKit
import CuefinCore
import SwiftUI

public enum CuefinApplication {
    @MainActor public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        if CommandLine.arguments.dropFirst().first == "--render-icon", CommandLine.arguments.count == 3 {
            do { try IconArtwork.write(to: URL(fileURLWithPath: CommandLine.arguments[2])) }
            catch { fputs("Unable to render application icon.\n", stderr); exit(1) }
            return
        }
        if CommandLine.arguments.contains("--self-test") {
            do {
                let config = try Provider.ollama.defaults.validated()
                let request = try ProviderRequest.make(configuration: config, key: "", input: ModelInput(question: "Ready?"))
                let reply = try Guidance.parse(#"Ready.<cue>{"marks":[{"type":"point","screen":1,"x":500,"y":500}]}</cue>"#,
                                               screens: [1], mode: .guide)
                guard request.url?.path == "/api/chat", reply.marks.count == 1, IllustrationAssets.script != nil,
                      IllustrationAssets.url("endeavour", type: "jpg") != nil,
                      LessonExample.allCases.allSatisfy({ $0.story() != nil }),
                      Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil,
                      Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil,
                      Bundle.main.url(forResource: "Cuefin", withExtension: "icns") != nil else { exit(1) }
                print("Cuefin app bundle, privacy descriptions, icon and model pipeline OK")
            } catch { exit(1) }
            return
        }
        let delegate = ApplicationDelegate(smokeTest: CommandLine.arguments.contains("--check-launch"))
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    private let model: Companion
    private let smokeTest: Bool

    init(smokeTest: Bool) {
        self.smokeTest = smokeTest
        self.model = smokeTest ? Companion(preferences: Preferences(), defaults: nil) : Companion()
        super.init()
    }

    private let shortcuts = Shortcuts()
    private lazy var overlays = OverlayController(model: model, shortcuts: shortcuts)
    private lazy var panel = CompanionPanel(model: model)
    private var item: NSStatusItem?
    private var outside: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item = status
        if let button = status.button {
            let symbol = NSImage(systemSymbolName: "cursorarrow.rays", accessibilityDescription: "Cuefin")
            symbol?.isTemplate = true
            button.image = symbol
            if symbol == nil { button.title = "C" }
            button.toolTip = "Cuefin · click to chat, right-click for controls"
            button.target = self
            button.action = #selector(statusClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        model.showPanel = { [weak self] in self?.show() }
        model.hidePanel = { [weak self] in self?.panel.orderOut(nil) }
        model.panelVisible = { [weak self] in self?.panel.isVisible == true }
        model.resizePanel = { [weak self] in self?.panel.toggleExpansion() }
        model.resetLayout = { [weak self] in self?.restoreLayout() }
        model.shortcutChanged = { [weak self] in
            guard let self else { return }
            self.shortcuts.chord = self.model.chord
        }
        model.suppressHold = { [weak self] in self?.shortcuts.suppress() }
        overlays.showAtNotch = { [weak self] screen in self?.show(center: screen) }
        shortcuts.onHold = { [weak self] event in
            guard let self else { return }
            if event == .began { self.model.startListening() }
            if event == .ended, self.model.awaitingRelease, !self.model.dictating {
                self.model.finishListening()
            }
        }
        shortcuts.onCommand = { [weak self] command, down in
            guard let self else { return }
            switch command {
            case .panel:
                if down { self.togglePanel(atPointer: true) }
            case .dictate:
                if down { self.model.startListening(dictation: true) }
                else if self.model.dictating && self.model.awaitingRelease { self.model.finishListening() }
            case .cancel:
                if down {
                    let wasSelecting = self.model.phase == .selecting
                    self.model.cancel()
                    if wasSelecting { self.show() }
                }
            }
        }
        if smokeTest {
            // Exercise the actual application run loop and panel without installing global shortcuts,
            // capturing the screen, prompting for permission, or touching personal settings.
            show()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, self.item?.button != nil, self.panel.isVisible,
                      self.panel.contentView?.bounds.width ?? 0 > 300, self.model.route == .welcome else {
                    fputs("Application launch check failed.\n", stderr)
                    exit(1)
                }
                self.model.completeSetup()
                self.panel.displayIfNeeded()
                self.panel.orderOut(nil)
                print("Menu bar, welcome panel and chat launched successfully.")
                NSApp.terminate(nil)
            }
            return
        }
        shortcuts.chord = model.chord
        if !shortcuts.start() { model.errorMessage = "A shortcut is already in use. You can still open Cuefin from the menu bar." }
        outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.panel.isVisible, !self.model.pinned, self.model.review == nil,
                      !self.model.isBusy, self.model.preferences.onboarded, self.model.route == .chat else { return }
                self.panel.orderOut(nil)
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(suspend),
            name: NSWorkspace.willSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(spaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(applicationChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        overlays.start()
        if !model.preferences.onboarded || model.errorMessage != nil || CommandLine.arguments.contains("--show") {
            show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.cancel()
        shortcuts.stop()
        if !smokeTest { overlays.stop() }
        if let outside { NSEvent.removeMonitor(outside) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if let item { NSStatusBar.system.removeStatusItem(item) }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        overlays.layoutChanged()
        if panel.isVisible { show() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    @objc private func suspend() {
        model.screenChanged()
        model.cancel()
        panel.orderOut(nil)
    }

    @objc private func spaceChanged() {
        if model.review != nil { model.decline() }
        model.floatingSuggestions = nil
        model.screenChanged()
    }

    @objc private func applicationChanged() {
        model.screenChanged()
    }

    @objc private func statusClicked() {
        guard let button = item?.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            func add(_ title: String, _ selector: Selector) {
                let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
                item.target = self
            }
            add("Open Cuefin", #selector(openPanel))
            if model.canCancel { add("Stop and clear", #selector(stop)) }
            if !model.paused && !model.isBusy && model.review == nil {
                let examples = NSMenu()
                for sample in LessonExample.allCases {
                    let entry = examples.addItem(withTitle: sample.title, action: #selector(openExample(_:)), keyEquivalent: "")
                    entry.target = self
                    entry.representedObject = sample.rawValue
                }
                let parent = menu.addItem(withTitle: "Visual examples", action: nil, keyEquivalent: "")
                menu.setSubmenu(examples, for: parent)
            }
            if model.preferences.onboarded {
                add(model.paused ? "Resume Cuefin" : "Pause Cuefin", #selector(togglePause))
                if !model.paused && !model.isBusy && model.review == nil {
                    add("Try a YouTube question…", #selector(exampleQuestion))
                }
                add("Settings…", #selector(openSettings))
            }
            add("Reset Window Layout", #selector(restoreLayout))
            menu.addItem(.separator())
            add("Quit Cuefin", #selector(quit))
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
        } else { togglePanel(atPointer: false) }
    }

    @objc private func openPanel() { show() }
    @objc private func togglePause() { model.togglePause() }
    @objc private func openSettings() { model.settings(.general) }
    @objc private func exampleQuestion() { model.tryVideoExample { NSWorkspace.shared.open($0) } }
    @objc private func openExample(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let sample = LessonExample(rawValue: raw) else { return }
        model.showExample(sample)
    }
    @objc private func stop() { model.cancel() }
    @objc private func quit() { NSApplication.shared.terminate(nil) }

    @objc private func restoreLayout() {
        panel.resetPlacement()
        show()
    }

    private func togglePanel(atPointer: Bool) {
        if panel.isVisible { panel.orderOut(nil) }
        else { show(center: atPointer ? NSScreen.underPointer : nil) }
    }

    private func show(center: NSScreen? = nil) {
        let anchor = item?.button?.window
        let openScreen = panel.isVisible ? panel.screen : nil
        guard let screen = center ?? openScreen ?? panel.savedScreen ?? anchor?.screen ?? NSScreen.underPointer else { return }
        if model.floatingSuggestions != nil { model.floatingSuggestions = nil }
        let mid = center == nil ? (openScreen == nil ? anchor?.frame.midX : panel.frame.midX) : nil
        panel.present(on: screen, anchorX: mid ?? screen.visibleFrame.midX)
        if model.route == .chat { model.focusRequest = UUID() }
    }
}
