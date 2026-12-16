import AppKit
import ApplicationServices
import CuefinCore

struct TargetApp: Equatable {
    let pid: pid_t
    let bundle: String
    let name: String

    @MainActor static var current: TargetApp? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let identifier = app.bundleIdentifier else { return nil }
        return TargetApp(pid: app.processIdentifier, bundle: identifier.lowercased(),
                         name: app.localizedName ?? identifier)
    }

    func allowed(excluding: Set<String>) -> Bool {
        let protected = ["com.apple.terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty",
                         "dev.warp.warp-stable", "org.alacritty", "net.kovidgoyal.kitty",
                         "com.apple.systempreferences", "com.apple.securityagent", "com.apple.keychainaccess",
                         "com.apple.passwords", "com.1password.1password", "com.bitwarden.desktop",
                         "com.apple.scripteditor2", "com.apple.automator"]
        return !protected.contains(bundle) && !excluding.contains(bundle)
    }
}

/// A local identity check. Never read field contents to identify a target.
struct FieldFocus {
    let element: AXUIElement
    let frame: CGRect
    let selection: NSRange?

    func matches(_ other: FieldFocus) -> Bool {
        CFEqual(element, other.element) && frame.equalTo(other.frame) && selection == other.selection
    }
}

struct ReviewTicket: Identifiable {
    static let stepLimit = 8
    let id = UUID()
    let action: Proposal
    let app: TargetApp
    let area: CaptureArea
    let scene: SceneSample
    let capturedAt: ContinuousClock.Instant
    let step: Int
    let goal: String
    var focus: FieldFocus?

    var marker: Mark? {
        guard let p = action.location else { return nil }
        return Mark(type: .point, screen: area.index, x: p.x, y: p.y, label: action.type == .click ? "Click here" : "Scroll here")
    }

    var expired: Bool { capturedAt.duration(to: .now) > .seconds(75) }
}

@MainActor
protocol DesktopActing {
    func perform(_ ticket: ReviewTicket, excluded: Set<String>) throws
    func focus(in app: TargetApp, excluded: Set<String>) -> FieldFocus?
    func insert(_ text: String, into app: TargetApp, focus: FieldFocus, excluded: Set<String>) throws
}

/// An intentionally narrow actuation surface. The model cannot request raw key codes, paths,
/// shortcuts, AppleScript, a shell, or blanket permission. Only the review UI calls perform.
@MainActor
struct MacActions: DesktopActing {
    private let changed = AppIssue("Your active app or target changed. No action was taken. Ask again to review a fresh step.")
    private let unsupported = AppIssue("That app or field can’t receive text safely. Copy the text from Cuefin instead.")

    func perform(_ ticket: ReviewTicket, excluded: Set<String>) throws {
        try check(ticket.app, excluded: excluded)
        guard !ticket.expired, ticket.area.stillConnected, (1...ReviewTicket.stepLimit).contains(ticket.step) else {
            throw changed
        }
        let action = ticket.action
        switch action.type {
        case .click, .scroll:
            guard let location = action.location, let primary = NSScreen.screens.first else { throw changed }
            let desktop = ticket.area.canvas.desktopPoint(location)
            let point = CGPoint(x: desktop.x, y: primary.frame.maxY - desktop.y)
            var hit: AXUIElement?
            let result = AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit)
            guard result == .success, let hit, belongs(hit, to: ticket.app), !isSecure(hit) else { throw changed }
            guard TargetApp.current == ticket.app else { throw changed }
            if action.type == .click {
                guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                         mouseCursorPosition: point, mouseButton: .left),
                      let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,
                                       mouseCursorPosition: point, mouseButton: .left)
                else { throw changed }
                down.flags = []
                up.flags = []
                down.post(tap: .cghidEventTap)
                up.post(tap: .cghidEventTap)
            } else {
                guard let direction = action.direction,
                      let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                          wheel1: direction == .down ? -360 : 360, wheel2: 0, wheel3: 0)
                else { throw changed }
                event.location = point
                event.flags = []
                event.post(tap: .cghidEventTap)
            }
        case .type:
            guard let text = action.text, let saved = ticket.focus,
                  ticket.area.frame.contains(saved.frame), saved.selection?.length == 0 else { throw unsupported }
            try insert(text, into: ticket.app, focus: saved, excluded: excluded)
        case .key:
            let codes: [Proposal.Key: CGKeyCode] = [.tab: 48, .escape: 53, .left: 123, .right: 124, .down: 125, .up: 126]
            guard let key = action.key, let code = codes[key],
                  let saved = ticket.focus, ticket.area.frame.contains(saved.frame),
                  let current = focus(in: ticket.app, excluded: excluded), saved.matches(current),
                  let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)
            else { throw changed }
            down.flags = []
            up.flags = []
            down.postToPid(ticket.app.pid)
            up.postToPid(ticket.app.pid)
        }
    }

    func focus(in app: TargetApp, excluded: Set<String>) -> FieldFocus? {
        guard (try? check(app, excluded: excluded)) != nil,
              let element = focusedElement(app), !isSecure(element),
              let primary = NSScreen.screens.first else { return nil }
        func value(_ key: String) -> AXValue? {
            guard let result = attribute(element, key),
                  CFGetTypeID(result) == AXValueGetTypeID() else { return nil }
            return (result as! AXValue)
        }
        var position = CGPoint.zero
        var size = CGSize.zero
        var range = CFRange()
        guard let point = value(kAXPositionAttribute), AXValueGetValue(point, .cgPoint, &position),
              let bounds = value(kAXSizeAttribute), AXValueGetValue(bounds, .cgSize, &size),
              size.width > 0, size.height > 0 else { return nil }
        let frame = CGRect(x: position.x, y: primary.frame.maxY - position.y - size.height,
                           width: size.width, height: size.height)
        var selection: NSRange?
        if let selected = value(kAXSelectedTextRangeAttribute), AXValueGetValue(selected, .cfRange, &range),
           range.location >= 0, range.length >= 0 {
            selection = NSRange(location: range.location, length: range.length)
        }
        return FieldFocus(element: element, frame: frame, selection: selection)
    }

    func insert(_ text: String, into app: TargetApp, focus saved: FieldFocus, excluded: Set<String>) throws {
        try check(app, excluded: excluded)
        guard let current = focus(in: app, excluded: excluded), saved.matches(current) else { throw changed }
        let element = current.element
        guard !isSecure(element),
              let role = attribute(element, kAXRoleAttribute) as? String,
              [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(role)
        else { throw unsupported }
        var writable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &writable) == .success,
              writable.boolValue, TargetApp.current == app,
              AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString) == .success
        else { throw unsupported }
    }

    private func check(_ app: TargetApp, excluded: Set<String>) throws {
        guard AXIsProcessTrusted() else { throw AppIssue("Enable Accessibility in Privacy to use this feature.") }
        guard TargetApp.current == app, app.allowed(excluding: excluded) else { throw changed }
    }

    private func focusedElement(_ app: TargetApp) -> AXUIElement? {
        guard let result = attribute(AXUIElementCreateApplication(app.pid), kAXFocusedUIElementAttribute),
              CFGetTypeID(result) == AXUIElementGetTypeID() else { return nil }
        let element = result as! AXUIElement
        return belongs(element, to: app) ? element : nil
    }

    private func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    private func belongs(_ element: AXUIElement, to app: TargetApp) -> Bool {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success && pid == app.pid
    }

    private func isSecure(_ element: AXUIElement) -> Bool {
        let role = attribute(element, kAXSubroleAttribute) as? String
        return role == kAXSecureTextFieldSubrole || (attribute(element, "AXProtectedContent") as? Bool) == true
    }
}
