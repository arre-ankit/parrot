import AppKit
import ParrotCore
import SwiftUI

enum Step: Int, CaseIterable { case welcome, hear, key, type, attempt }

/// The first run: one idea per screen. The same five bars wave, follow your voice,
/// close up into your talk key, become the switch, and end as your first dictation.
struct Onboarding: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var router: Router
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var heard = false
    @State private var keyDown = false
    @State private var keyTried = false
    @State private var asked = false
    @State private var startCount = 0
    @State private var monitor: Any?

    private var step: Step { router.step }
    private var tried: Dictation? { model.history.items.count > startCount ? model.history.items.last : nil }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            Stage(step: step, levels: model.levels, keyDown: keyDown, on: model.pasteAllowed, key: model.trigger.label)
                .frame(height: 210)
            VStack(spacing: 22) {
                headline.font(Fonts.sans(36, 600)).tracking(-0.7).multilineTextAlignment(.center).lineSpacing(2)
                    .frame(maxWidth: 760).fixedSize(horizontal: false, vertical: true)
                detail
            }
            // A fixed height keeps the mark in one place from step to step.
            .frame(height: 244, alignment: .top).padding(.top, 34).id(step).transition(.opacity)
            Spacer(minLength: 20)
            footer
        }
        .padding(.horizontal, 40).padding(.bottom, 30).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.ground)
        .animation(still ? nil : Theme.ease, value: step)
        .onAppear { watchKey(); enter(step) }
        .onDisappear { model.stopMeter(); model.paused = false; if let monitor { NSEvent.removeMonitor(monitor) } }
        .onChange(of: step) { _, s in enter(s) }
        .onChange(of: model.micAllowed) { _, ok in if ok, step == .hear { model.startMeter() } }
        .onChange(of: model.levels) { _, l in if step == .hear, !heard, l.suffix(6).filter({ $0 > 0.5 }).count >= 4 { heard = true } }
        .onChange(of: model.pasteAllowed) { _, ok in
            guard ok, step == .type else { return }
            NSApp.activate(ignoringOtherApps: true)     // come back from System Settings
            Task { try? await Task.sleep(for: .seconds(1.3)); if step == .type { router.step = .attempt } }
        }
        .onChange(of: tried?.id) { _, id in
            guard id != nil, step == .attempt else { return }
            // Long enough to read the words, then on to the main screen.
            Task { try? await Task.sleep(for: .seconds(1.8)); if router.pane == .setup, step == .attempt { finish() } }
        }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(500)); model.refresh() } }
    }

    // MARK: Words

    private var headline: Text {
        let s = switch step {
        case .welcome: "Say it and Parrot types it"
        case .hear: !model.micAllowed ? "Let Parrot hear you, only on this Mac" : heard ? "Parrot can hear you" : "Say something to move the bars"
        case .key: keyTried ? "That’s your talk key" : "Pick your talk key and press it"
        case .type: model.pasteAllowed ? "Parrot can type for you" : "Let Parrot type for you"
        case .attempt: tried != nil ? "It works like this in every app" : "Hold \(model.trigger.label), talk, then let go"
        }
        return Text(s).foregroundStyle(Theme.ink)
    }

    @ViewBuilder private var detail: some View {
        switch step {
        case .welcome:
            EmptyView()
        case .hear:
            if model.micBlocked { small("Turn the microphone on for Parrot in System Settings") }
        case .key:
            VStack(spacing: 14) {
                Segmented(options: Trigger.allCases.map { ($0, $0.label) }, value: $model.trigger)
                    .onChange(of: model.trigger) { _, _ in keyTried = false }
                KeyWarnings().multilineTextAlignment(.center).frame(maxWidth: 480)
            }
        case .type:
            if !model.pasteAllowed {
                if asked {
                    VStack(alignment: .leading, spacing: 9) {
                        line("1", "If macOS asks, choose Open System Settings")
                        line("2", "Find Parrot in the list and turn its switch on")
                        line("3", "Come back here once it’s on")
                    }
                } else { small("macOS calls this Accessibility, and Parrot uses it to notice your talk key and paste your words") }
            }
        case .attempt:
            let talking = if case .listening = model.phase { true } else { false }
            Text(talking ? (model.partial.isEmpty ? "Listening…" : model.partial) : tried?.text ?? problem ?? "Try “Hello, this is my first message.”")
                .sans(18, 400, talking && !model.partial.isEmpty || (!talking && tried != nil) ? Theme.ink : Theme.ink2)
                .lineLimit(3).truncationMode(.head).multilineTextAlignment(.center)
                .padding(.horizontal, 24).padding(.vertical, 18).frame(width: 520).frame(minHeight: 66)
                .background(Theme.panel, in: .rect(cornerRadius: 26))
        }
    }

    private var problem: String? { if case .message(let m) = model.phase { m } else { nil } }

    private func small(_ s: String) -> some View {
        Text(s).sans(15.5, 400, Theme.ink2).multilineTextAlignment(.center).frame(maxWidth: 440)
    }
    private func line(_ n: String, _ s: String) -> some View {
        HStack(spacing: 11) {
            Text(n).sans(12.5, 600).frame(width: 24, height: 24).background(Theme.panel, in: .circle)
            Text(s).sans(15, 500, Theme.ink2)
        }
    }

    // MARK: Moving on

    private var footer: some View {
        VStack(spacing: 24) {
            HStack(spacing: 8) { primary }.frame(height: 50)
            ZStack {
                HStack(spacing: 5) {
                    ForEach(Step.allCases, id: \.self) { s in
                        Capsule().fill(s == step ? Theme.accent : Theme.mute).frame(width: 5, height: s == step ? 20 : 10)
                    }
                }
                .frame(height: 22).accessibilityElement().accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
                HStack {
                    if step != .welcome { Button("Back") { router.step = Step(rawValue: step.rawValue - 1)! }.buttonStyle(Pill(kind: .quiet)) }
                    Spacer()
                    Button("Set up later", action: finish).buttonStyle(Pill(kind: .quiet))
                }
            }
        }
    }

    @ViewBuilder private var primary: some View {
        switch step {
        case .welcome: go("Set up Parrot")
        case .hear:
            if model.micAllowed { go("Continue") }
            else { big(model.micBlocked ? "Open System Settings" : "Allow microphone") { model.askForMic() } }
        case .key: go("Continue")
        case .type:
            if model.pasteAllowed { go("Continue") }
            else { big(asked ? "Open it again" : "Turn it on") { model.askForAccessibility(again: asked); asked = true } }
        case .attempt:
            if tried != nil { big("Start using Parrot", finish) }
            else if !model.pasteAllowed { big("Turn on typing first") { router.step = .type } }
        }
    }

    private func big(_ t: String, _ act: @escaping () -> Void) -> some View { Button(t, action: act).buttonStyle(Pill(height: 50)).keyboardShortcut(.defaultAction) }
    private func go(_ t: String) -> some View { big(t) { router.step = Step(rawValue: step.rawValue + 1)! } }

    private func finish() { model.onboarded = true; router.pane = .home }

    private func enter(_ s: Step) {
        // The talk key only dictates on the last step; before that it is just being tried.
        model.paused = s != .attempt
        if s == .hear, model.micAllowed { model.startMeter() } else { model.stopMeter() }
        if s == .attempt { startCount = model.history.items.count }
        if s == .type { asked = false }
        keyDown = false
    }

    /// Sees the key inside this window, so it can be tried before any permission is given.
    private func watchKey() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { e in
            if router.pane == .setup, router.step == .key, Int64(e.keyCode) == model.trigger.keyCode {
                keyDown = UInt64(e.modifierFlags.rawValue) & model.trigger.flag != 0
                if keyDown { keyTried = true }
            }
            return e
        }
    }
}

/// Five bars that become whatever the step is about.
private struct Stage: View {
    let step: Step, levels: [Float], keyDown: Bool, on: Bool, key: String
    @Environment(\.accessibilityReduceMotion) private var still

    private struct Shape { var x: CGFloat, w: CGFloat, h: CGFloat, r: CGFloat, color: Color }

    var body: some View {
        TimelineView(.animation(paused: step != .welcome || still)) { t in
            let now = t.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<5, id: \.self) { i in
                    let s = shape(i, now)
                    RoundedRectangle(cornerRadius: s.r).fill(s.color).frame(width: s.w, height: s.h).offset(x: s.x)
                }
                Text(key).font(Fonts.sans(34, 600)).foregroundStyle(.white).opacity(step == .key ? 1 : 0)
            }
            .scaleEffect(step == .key && keyDown ? 0.94 : 1)
        }
        .frame(maxWidth: .infinity)
        .animation(still ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.7), value: step)
        .animation(still ? nil : Theme.ease, value: on)
        .animation(Theme.fast, value: keyDown)
        .animation(.linear(duration: 0.09), value: levels)
        .accessibilityHidden(true)
    }

    private func shape(_ i: Int, _ now: Double) -> Shape {
        let rest: [CGFloat] = [0.35, 0.75, 1, 0.55, 0.3]
        let x = CGFloat(i - 2) * 46
        switch step {
        case .welcome:
            let sway = still ? 0 : CGFloat(sin(now * 1.7 + Double(i) * 0.9)) * 0.13
            return Shape(x: x, w: 26, h: max(26, (rest[i] + sway) * 170), r: 13, color: Theme.accent)
        case .hear, .attempt:
            // Newest sound in the middle bar, spreading outwards.
            let v = levels.suffix(9).dropLast(abs(i - 2) * 3).last ?? 0
            return Shape(x: x, w: 26, h: 26 + CGFloat(v) * rest[i] * 170, r: 13, color: Theme.accent)
        case .key:
            return Shape(x: 0, w: 176, h: 124, r: 28, color: keyDown ? Theme.accent : Theme.ink)
        case .type:
            if i == 4 { return Shape(x: on ? 44 : -44, w: 84, h: 84, r: 42, color: .white) }
            return Shape(x: 0, w: 188, h: 100, r: 50, color: on ? Theme.accent : Theme.mute)
        }
    }
}
