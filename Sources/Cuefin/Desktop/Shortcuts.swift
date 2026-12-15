import AppKit
import Carbon.HIToolbox
import CuefinCore

/// Carbon registers only Cuefin's specific shortcuts. Modifier-only push-to-talk reads the
/// aggregate modifier mask and never installs a global keystroke monitor.
@MainActor
final class Shortcuts {
    enum Command: UInt32 { case panel = 1, dictate, cancel }
    var onCommand: ((Command, Bool) -> Void)?
    var onHold: ((HoldGate.Event) -> Void)?
    var chord: HoldShortcut = .off { didSet { if chord != oldValue { gate.suppressUntilRelease() } } }
    private var gate = HoldGate()
    private var registrations: [Command: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private var timer: Timer?
    private static let signature: OSType = 0x4355464E // CUFN

    func start() -> Bool {
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard result == noErr, id.signature == 0x4355464E, let command = Command(rawValue: id.id) else {
                return OSStatus(eventNotHandledErr)
            }
            let shortcuts = Unmanaged<Shortcuts>.fromOpaque(context).takeUnretainedValue()
            let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            MainActor.assumeIsolated { shortcuts.onCommand?(command, down) }
            return noErr
        }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
        let panel = register(.panel, key: kVK_Space, modifiers: optionKey | shiftKey)
        let dictate = register(.dictate, key: kVK_ANSI_D, modifiers: optionKey | shiftKey)
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        timer.tolerance = 0.008
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        return status == noErr && panel && dictate
    }

    func setCancellation(_ active: Bool) {
        if active, registrations[.cancel] == nil {
            _ = register(.cancel, key: kVK_Escape, modifiers: 0)
        } else if !active, let hotkey = registrations.removeValue(forKey: .cancel) {
            UnregisterEventHotKey(hotkey)
        }
    }

    func suppress() { gate.suppressUntilRelease() }

    func stop() {
        timer?.invalidate()
        timer = nil
        for key in registrations.values { UnregisterEventHotKey(key) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private func register(_ command: Command, key: Int, modifiers: Int) -> Bool {
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: command.rawValue)
        let result = RegisterEventHotKey(UInt32(key), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &reference)
        if let reference { registrations[command] = reference }
        return result == noErr
    }

    private func sample() {
        guard chord != .off else { return }
        let flags = CGEventSource.flagsState(.combinedSessionState)
        let relevant: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
        if let event = gate.update(pressed: flags.intersection(relevant) == chord.flags,
                                   now: ProcessInfo.processInfo.systemUptime) {
            onHold?(event)
        }
    }
}
