import Foundation

/// The key you hold to talk.
public enum Trigger: String, CaseIterable, Codable, Sendable {
    case rightCommand, rightOption, rightControl, fn     // the order they are offered in; the first is the default

    public var keyCode: Int64 {
        switch self {
        case .fn: 63
        case .rightCommand: 54
        case .rightOption: 61
        case .rightControl: 62
        }
    }

    /// Bit in the event flags that is set while this exact key is down.
    public var flag: UInt64 {
        switch self {
        case .fn: 0x800000
        case .rightCommand: 0x10
        case .rightOption: 0x40
        case .rightControl: 0x2000
        }
    }

    public var label: String {
        switch self {
        case .fn: "fn"
        case .rightCommand: "Right ⌘"
        case .rightOption: "Right ⌥"
        case .rightControl: "Right ⌃"
        }
    }
}

public enum ShortcutAction: Equatable, Sendable { case start, lock, finish, cancel }

/// Turns raw key events into dictation actions.
///
/// Hold and release: dictate. Double-tap, or Space while holding: hands-free until the next press.
/// Esc cancels. Any other key while holding means the trigger was used as a modifier, so it cancels too.
public struct ShortcutMachine: Sendable {
    public enum State: Equatable, Sendable {
        case idle
        case holding(since: TimeInterval)
        case waitingForSecondTap(until: TimeInterval)
        case locked
    }

    public static let tapLength: TimeInterval = 0.28
    public static let doubleTapWindow: TimeInterval = 0.35
    static let space: Int64 = 49, escape: Int64 = 53

    public private(set) var state: State = .idle
    public init() {}

    public mutating func triggerDown(at t: TimeInterval) -> ShortcutAction? {
        switch state {
        case .idle: state = .holding(since: t); return .start
        case .waitingForSecondTap: state = .locked; return .lock
        case .locked: state = .idle; return .finish
        case .holding: return nil
        }
    }

    public mutating func triggerUp(at t: TimeInterval) -> ShortcutAction? {
        guard case .holding(let since) = state else { return nil }
        if t - since < Self.tapLength {
            state = .waitingForSecondTap(until: t + Self.doubleTapWindow)
            return nil
        }
        state = .idle
        return .finish
    }

    /// `swallow` is true when the key must not reach the app in front.
    public mutating func keyDown(_ code: Int64) -> (action: ShortcutAction?, swallow: Bool) {
        switch (state, code) {
        case (.idle, _): return (nil, false)
        case (_, Self.escape): state = .idle; return (.cancel, true)
        case (.holding, Self.space): state = .locked; return (.lock, true)
        case (.locked, _): return (nil, false)
        default: state = .idle; return (.cancel, false)
        }
    }

    /// Call when the double-tap window may have closed.
    public mutating func tick(at t: TimeInterval) -> ShortcutAction? {
        guard case .waitingForSecondTap(let until) = state, t >= until else { return nil }
        state = .idle
        return .cancel
    }

    /// Hands-free dictation started from a button instead of the keyboard.
    public mutating func lock() { state = .locked }
    public mutating func reset() { state = .idle }
}
