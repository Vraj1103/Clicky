import AppKit
import CuefinCore
import SwiftUI

/// A button occupies only its own panel. The space between buttons is an ordinary part of the
/// desktop. Selecting one prepares a draft, so an accidental click cannot submit another image.
@MainActor
final class FollowUpPanels {
    private var windows: [NSPanel] = []
    private var displayed: UUID?

    func hide() {
        guard displayed != nil else { return }
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
        displayed = nil
    }

    func update(model: Companion, on screen: NSScreen, avoiding target: CGPoint?) {
        guard let turn = model.floatingSuggestions, !model.panelVisible(), model.preferences.showSuggestions,
              model.phase == .ready, model.compose.isEmpty, model.mode == .guide else { hide(); return }
        guard turn != displayed else { return }
        hide()
        displayed = turn

        let bounds = screen.visibleFrame
        let count = min(3, Int(bounds.width / 274), model.suggestions.count)
        guard count > 0 else { return }
        let prompts = model.suggestions.prefix(count)
        let widths: [CGFloat] = prompts.map { suggestion in
            let font = NSFont.systemFont(ofSize: 13, weight: .medium)
            return min(260, max(100, ceil((suggestion as NSString).size(withAttributes: [.font: font]).width) + 57))
        }
        let width = widths.reduce(0, +) + CGFloat(count - 1) * 8
        let row = CGRect(x: bounds.midX - width/2, y: bounds.maxY - 55, width: width, height: 38)
        if let target, row.insetBy(dx: -70, dy: -72).contains(target) { return }
        var x = row.minX
        for (prompt, width) in zip(prompts, widths) {
            let frame = CGRect(x: x, y: row.minY, width: width, height: row.height).integral
            let window = PromptPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: false)
            window.level = .statusBar
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.sharingType = .none
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            let button = FollowUpButton(prompt: prompt) { [weak model] in model?.draftFollowUp(prompt, for: turn) }
            let host = FirstClickView(rootView: button)
            host.sizingOptions = []
            window.contentView = host
            window.setFrame(frame, display: true)
            window.orderFrontRegardless()
            windows.append(window)
            x += width + 8
        }
    }
}

private final class PromptPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class FirstClickView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct FollowUpButton: View {
    let prompt: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(prompt).font(.rounded(13, .medium)).lineLimit(1)
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.ocean)
            }
            .padding(.horizontal, 13).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.panelPaper, in: Capsule())
            .overlay(Capsule().strokeBorder(hovered ? Color.ocean : Color.hairline))
            .contentShape(Capsule())
        }.buttonStyle(.plain)
            .help("Draft a follow-up question\n" + prompt)
            .accessibilityLabel("Draft a follow-up question. " + prompt)
            .onHover { hovered = $0 }
    }
}
