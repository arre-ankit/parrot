import AppKit
import ParrotCore

/// Watches for the talk key everywhere, on its own thread so a busy window never slows typing.
/// It looks at key codes only to spot the shortcut, and keeps none of them.
final class KeyListener: @unchecked Sendable {
    private let lock = NSLock()
    private var machine = ShortcutMachine()
    private var trigger: Trigger
    private var tap: CFMachPort?
    private let act: @MainActor (ShortcutAction) -> Void

    init(trigger: Trigger, act: @escaping @MainActor (ShortcutAction) -> Void) {
        self.trigger = trigger; self.act = act
    }

    var isRunning: Bool { lock.withLock { tap != nil } }

    /// Needs the Accessibility permission. Returns false until it is granted.
    @discardableResult func start() -> Bool {
        if isRunning { return true }
        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue | 1 << CGEventType.keyDown.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: { _, type, event, ctx in
            let me = Unmanaged<KeyListener>.fromOpaque(ctx!).takeUnretainedValue()
            return me.handle(type, event) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: me) else { return false }
        lock.withLock { tap = port }
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    func setTrigger(_ t: Trigger) { lock.withLock { trigger = t; machine.reset() } }
    func enterHandsFree() { lock.withLock { machine.lock() } }
    func reset() { lock.withLock { machine.reset() } }

    /// Returns true when the event must not reach other apps.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Key-ups may have been missed, so forget any half-finished press.
            let (port, wasActive) = lock.withLock { () -> (CFMachPort?, Bool) in
                defer { machine.reset() }
                return (tap, machine.state != .idle)
            }
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            if wasActive { send(.cancel) }
            return false
        }
        let now = ProcessInfo.processInfo.systemUptime
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        var action: ShortcutAction?, swallow = false, armTimer = false
        lock.withLock {
            if type == .keyDown {
                (action, swallow) = machine.keyDown(code)
            } else if code == trigger.keyCode {
                if event.flags.rawValue & trigger.flag != 0 {
                    action = machine.triggerDown(at: now)
                } else {
                    action = machine.triggerUp(at: now)
                    if case .waitingForSecondTap = machine.state { armTimer = true }
                }
            }
        }
        if let action { send(action) }
        if armTimer {
            DispatchQueue.main.asyncAfter(deadline: .now() + ShortcutMachine.doubleTapWindow + 0.02) { [self] in
                let a = lock.withLock { machine.tick(at: ProcessInfo.processInfo.systemUptime) }
                if let a { send(a) }
            }
        }
        return swallow
    }

    private func send(_ a: ShortcutAction) { DispatchQueue.main.async { MainActor.assumeIsolated { self.act(a) } } }
}
