#if DEBUG
import AppKit
import SwiftUI
import ParrotCore

/// Test hooks, absent from release builds. Used by scripts/check_ui.sh with a throwaway PARROT_HOME.
/// PARROT_SPEAK: WAV files (comma separated) to run through the real recognition path.
/// PARROT_SHOTS: folder for pictures of every screen.
@MainActor enum Debug {
    static func run(_ app: AppDelegate) {
        let env = ProcessInfo.processInfo.environment
        setbuf(stdout, nil)
        guard env["PARROT_HOME"] != nil, let shots = env["PARROT_SHOTS"] else { return }
        if let mix = env["PARROT_MIX"] { Task { await languages(app, mix); NSApp.terminate(nil) }; return }
        Task {
            for f in (env["PARROT_SPEAK"] ?? "").split(separator: ",") {
                let before = app.model.history.items.count, t = Date()
                app.model.transcribe(try! Wave.read(URL(fileURLWithPath: String(f))))
                while app.model.history.items.count == before, Date().timeIntervalSince(t) < 10 { try? await Task.sleep(for: .milliseconds(5)) }
                print(String(format: "%.0f ms", Date().timeIntervalSince(t) * 1000), app.model.history.items.last?.text ?? "nothing")
            }
            let levels = (0..<AppModel.barCount).map { Float(abs(sin(Double($0) * 0.9)) * 0.7 + 0.15) }
            app.router.pane = .setup
            app.model.pose(mic: false, typing: false)
            for (name, step, mic, typing) in [("1-welcome", Step.welcome, false, false), ("2-mic", .hear, false, false), ("2-mic-on", .hear, true, false),
                                              ("3-key", .key, true, false), ("4-type", .type, true, false), ("4-type-on", .type, true, true), ("5-try", .attempt, true, true)] {
                app.router.step = step
                app.model.pose(mic: mic, typing: typing)
                app.model.pose(.idle, levels: step == .hear && mic || step == .attempt ? levels : nil)
                try? await Task.sleep(for: .milliseconds(900))
                snap(app.window.contentView!, "\(shots)/setup-\(name).png")
            }
            if let f = env["PARROT_SPEAK"]?.split(separator: ",").first {
                let before = app.model.history.items.count
                app.model.transcribe(try! Wave.read(URL(fileURLWithPath: String(f))))
                try? await Task.sleep(for: .milliseconds(900))
                print("first recording: added", app.model.history.items.count - before, "still showing it:", app.router.pane == .setup)
                snap(app.window.contentView!, "\(shots)/setup-6-done.png")
                try? await Task.sleep(for: .milliseconds(1800))
                print("then on main screen:", app.router.pane == .home, "setup finished:", app.model.onboarded)
                app.model.history.delete(Array(app.model.history.items.suffix(1)))
            }
            app.model.onboarded = true
            app.model.pose(mic: true, typing: false)
            for (name, pane) in [("home", Pane.home), ("insights", .insights), ("words", .words), ("languages", .languages), ("settings", .settings)] {
                app.router.pane = pane
                try? await Task.sleep(for: .milliseconds(700))
                snap(app.window.contentView!, "\(shots)/\(name).png")
            }
            app.router.pane = .insights
            try? await Task.sleep(for: .milliseconds(1200))
            NSApp.activate(ignoringOtherApps: true); app.window.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .milliseconds(300))
            print("window in front:", app.window.isKeyWindow)
            // Real clicks: a feather, then the wing, then empty space.
            for (name, x, y) in [("feather", 860.0, 487.0), ("wing", 953, 307), ("away", 620, 500)] {
                let at = NSPoint(x: x, y: app.window.contentView!.bounds.height - y)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    app.window.sendEvent(NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                            windowNumber: app.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
                    try? await Task.sleep(for: .milliseconds(60))
                }
                try? await Task.sleep(for: .milliseconds(350))
                snap(app.window.contentView!, "\(shots)/click-\(name).png")
            }
            func page(_ v: NSView) -> NSScrollView? { v as? NSScrollView ?? v.subviews.lazy.compactMap(page).first }
            page(app.window.contentView!)?.contentView.scroll(to: .init(x: 0, y: 760))
            try? await Task.sleep(for: .milliseconds(300))
            snap(app.window.contentView!, "\(shots)/insights-2.png")
            let full = app.window.frame, m = app.model
            let strip = VStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { k in
                    HStack(spacing: 8) { ForEach([0.15, 0.42, 0.53, 0.66, 0.74], id: \.self) { SettingScene(kind: [.login, .login, .sounds][k], on: k != 1, at: $0).frame(width: 301) } }
                }
            }.padding(8).background(.white)
            if let c = ImageRenderer(content: strip).cgImage {
                try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(shots)/scenes.png"))
            }
            app.router.pane = .settings
            for (i, on) in [true, true, true, false].enumerated() {
                m.preview = on; m.fillers = on; m.sounds = on; m.keepAudio = on
                try? await Task.sleep(for: .milliseconds(1100))
                snap(app.window.contentView!, "\(shots)/scene-\(i).png")
            }
            m.preview = true; m.fillers = true; m.sounds = true; m.keepAudio = true
            app.router.pane = .insights
            try? await Task.sleep(for: .milliseconds(1100))
            page(app.window.contentView!)?.contentView.scroll(to: .zero)
            app.window.setContentSize(.init(width: 1040, height: 700))
            try? await Task.sleep(for: .milliseconds(400))
            snap(app.window.contentView!, "\(shots)/insights-small.png")
            app.window.setFrame(full, display: true)
            app.router.pane = .home
            app.model.sidebar = false
            try? await Task.sleep(for: .milliseconds(700))
            snap(app.window.contentView!, "\(shots)/home-collapsed.png")
            app.model.sidebar = true
            app.model.pose(mic: true, typing: true)
            try? await Task.sleep(for: .milliseconds(400))
            func scroller(_ v: NSView) -> NSScrollView? { v as? NSScrollView ?? v.subviews.lazy.compactMap(scroller).first }
            if let sv = scroller(app.window.contentView!) {
                print("scroll offset at rest:", sv.contentView.bounds.origin.y)
                sv.contentView.scroll(to: .init(x: 0, y: 81))
                try? await Task.sleep(for: .milliseconds(300))
                snap(app.window.contentView!, "\(shots)/home-scrolled.png")
                sv.contentView.scroll(to: .zero)
            }
            app.router.open = app.model.history.items.last?.id
            app.model.pose(.listening(handsFree: true), levels: levels, partial: "Move the launch to Thursday and tell the design team")
            try? await Task.sleep(for: .milliseconds(700))
            snap(app.window.contentView!, "\(shots)/home-recording.png")
            app.model.pose(.idle)
            app.router.open = nil
            app.router.fixing = app.model.history.items.last?.id
            try? await Task.sleep(for: .milliseconds(500))
            // Type into the focused field like a person would.
            if let editor = app.window.firstResponder as? NSTextView {
                editor.selectAll(nil)
                editor.insertText("Let's move the DevSignal launch to Thursday. I will tell Ankit, and can you check that the pricing page is ready?", replacementRange: editor.selectedRange())
            } else { print("FIX FIELD NOT FOCUSED", app.window.firstResponder as Any) }
            try? await Task.sleep(for: .milliseconds(500))
            snap(app.window.contentView!, "\(shots)/home-fixing.png")
            for (name, p, text) in [("hold", Phase.listening(handsFree: false), "Move the launch to Thursday and tell the design team"),
                                    ("free", .listening(handsFree: true), ""), ("thinking", .thinking, ""), ("done", .done, ""),
                                    ("message", .message("Didn’t catch that"), "")] {
                app.model.pose(p, levels: levels, partial: text)
                try? await Task.sleep(for: .milliseconds(700))
                snap(app.hud.view, "\(shots)/hud-\(name).png")
            }
            NSApp.terminate(nil)
        }
    }

    /// Downloads the packs a mix needs, then streams each file live and transcribes it. "en,es,hi|a.wav|b.wav"
    static func languages(_ app: AppDelegate, _ mix: String) async {
        let parts = mix.split(separator: "|").map(String.init), packs = app.model.packs
        let langs = parts[0].split(separator: ",").compactMap { packs.language(String($0)) }
        for l in langs {
            let t = Date()
            packs.download(l.pack)
            while true {
                if packs.status(l.pack) == .ready { break }
                if case .failed(let m) = packs.status(l.pack) { print("FAILED", l.code, m); return }
                try? await Task.sleep(for: .milliseconds(50))
            }
            print(l.code, "ready after", String(format: "%.1f s", Date().timeIntervalSince(t)))
        }
        let engine = SpeechEngine(support: packs.support)
        let choices = langs.map { SpeechEngine.Choice(code: $0.code, model: packs.file($0.pack)) }
        for f in parts.dropFirst() {
            let s = try! Wave.read(URL(fileURLWithPath: f))
            var updates: [String] = []
            engine.beginLive(choices, dictionary: "") { t in DispatchQueue.main.async { updates.append(t) } }
            for i in stride(from: 0, to: s.count, by: 1600) { engine.feed(Array(s[i..<min(i + 1600, s.count)])) }
            let r = await withCheckedContinuation { c in engine.transcribe(s, choices, dictionary: ProcessInfo.processInfo.environment["PARROT_WORDS"] ?? "") { c.resume(returning: $0) } }
            try? await Task.sleep(for: .milliseconds(50))
            print("live (\(updates.count) updates):", updates.last ?? "none")
            if case .success(let v) = r { print("final [\(v.code)]:", v.text) } else { print("final:", r) }
        }
    }

    /// The window exactly as the screen shows it. macOS lets an app capture its own windows without permission.
    static func snap(_ v: NSView, _ path: String) {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let w = v.window, let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return }
        let capture = unsafeBitCast(f, to: Capture.self)
        // 8: only this window. 1: without its shadow.
        guard let img = capture(.null, 8, UInt32(w.windowNumber), 1)?.takeRetainedValue() else { return print("no image for", path) }
        try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
#endif
