/// Debounce a modifier chord. Ignore short taps and require a full release after cancellation.
public struct HoldGate: Sendable {
    public enum Event { case began, ended }
    private enum State { case idle, waiting(Double), active, suppressed }
    private var state = State.idle
    public init() {}

    public mutating func suppressUntilRelease() { state = .suppressed }

    public mutating func update(pressed: Bool, now: Double) -> Event? {
        if !pressed {
            defer { state = .idle }
            if case .active = state { return .ended }
            return nil
        }
        switch state {
        case .idle: state = .waiting(now)
        case .waiting(let start) where now - start >= 0.16:
            state = .active
            return .began
        default: break
        }
        return nil
    }
}
