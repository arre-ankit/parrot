import AppKit
import AVFoundation
import ParrotCore
import ServiceManagement

enum Phase: Equatable { case idle, listening(handsFree: Bool), thinking, done, message(String) }

/// Runs a dictation from key press to pasted text, and holds the settings.
@MainActor final class AppModel: ObservableObject {
    static let barCount = 26

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var levels = [Float](repeating: 0, count: barCount)
    @Published private(set) var partial = ""
    @Published private(set) var micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @Published private(set) var pasteAllowed = false
    @Published private(set) var wisprRunning = false

    // Settings
    @Published var trigger: Trigger { didSet { save(trigger.rawValue, "trigger"); keys.setTrigger(trigger) } }
    @Published var codes: [String] { didSet { save(codes, "codes"); warmUp() } }
    @Published var words: [String] { didSet { save(words, "words") } }
    @Published var preview: Bool { didSet { save(preview, "preview") } }
    @Published var sounds: Bool { didSet { save(sounds, "sounds") } }
    @Published var fillers: Bool { didSet { save(fillers, "fillers") } }
    @Published var keepAudio: Bool { didSet { save(keepAudio, "keepAudio") } }
    @Published var sidebar: Bool { didSet { save(sidebar, "sidebar") } }
    @Published var onboarded: Bool { didSet { save(onboarded, "onboarded") } }

    let history = History()
    let packs = PackStore()
    private let recorder = Recorder()
    private let engine: SpeechEngine
    private let store: UserDefaults
    private var keys: KeyListener!
    /// While onboarding tries the key out, pressing it should not start a dictation.
    var paused = false
    private var metering = false
    private var posed = false
    private var run = 0                 // ignores late callbacks from an earlier dictation
    private var limit: Task<Void, Never>?

    init() {
        let d = ProcessInfo.processInfo.environment["PARROT_HOME"] == nil ? UserDefaults.standard : UserDefaults(suiteName: "dev.parrot.test")!
        store = d
        if !Home.isTest, d.object(forKey: "codes") == nil, d.object(forKey: "trigger") == nil,
           let old = d.persistentDomain(forName: "dev.pigeon.dictation") {
            for k in ["trigger", "codes", "words", "preview", "sounds", "fillers", "keepAudio", "sidebar", "onboarded"] {
                if let v = old[k] { d.set(v, forKey: k) }
            }
        }
        d.register(defaults: ["trigger": Trigger.allCases[0].rawValue, "codes": ["en"], "preview": true, "sounds": true, "fillers": true, "keepAudio": true, "sidebar": true])
        trigger = Trigger(rawValue: d.string(forKey: "trigger")!) ?? Trigger.allCases[0]
        codes = d.stringArray(forKey: "codes") ?? ["en"]
        words = d.stringArray(forKey: "words") ?? []
        preview = d.bool(forKey: "preview"); sounds = d.bool(forKey: "sounds"); fillers = d.bool(forKey: "fillers")
        keepAudio = d.bool(forKey: "keepAudio"); sidebar = d.bool(forKey: "sidebar"); onboarded = d.bool(forKey: "onboarded")
        engine = SpeechEngine(support: packs.support)
        keys = KeyListener(trigger: trigger) { [weak self] in self?.handle($0) }
        packs.onReady = { [weak self] in self?.warmUp() }
        refresh()
        warmUp()
    }

    private func save(_ v: Any, _ k: String) { store.set(v, forKey: k) }
    private func warmUp() { engine.warmUp(choices) }

    /// Checks permissions and turns the shortcut on as soon as it is allowed.
    func refresh() {
        if posed { return }
        let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        let paste = Paster.allowed && keys.start()
        let wispr = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.electron.wispr-flow" }
        if mic != micAllowed { micAllowed = mic }
        if paste != pasteAllowed { pasteAllowed = paste }
        if wispr != wisprRunning { wisprRunning = wispr }
    }

    /// The fn key also opens emoji or switches keyboards unless this is set to "Do Nothing".
    var fnKeyBusy: Bool {
        (UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int ?? 2) != 0
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set { objectWillChange.send(); try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
    }

    func askForMic() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in Task { @MainActor in self.refresh() } }
        } else { openSettings("com.apple.preference.security?Privacy_Microphone") }
    }

    var micBlocked: Bool { [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .audio)) }

    /// Asks macOS to list Parrot under Accessibility. A switch left by an older build looks on but does
    /// nothing, so Parrot first clears its own entry (no other app's), leaving one switch that works.
    func askForAccessibility(again: Bool) {
        if again { return openSettings("com.apple.preference.security?Privacy_Accessibility") }
        guard !Paster.allowed, !Home.isTest, let id = Bundle.main.bundleIdentifier else { return }
        let reset = Process()
        reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        reset.arguments = ["reset", "Accessibility", id]
        reset.standardOutput = FileHandle.nullDevice
        let ask = { @Sendable in
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
        reset.terminationHandler = { _ in DispatchQueue.main.async(execute: ask) }
        do { try reset.run() } catch { ask() }
    }

    func openSettings(_ pane: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(pane)")!) }

    /// Chosen languages whose pack is on this Mac, first choice first.
    private var choices: [SpeechEngine.Choice] {
        codes.compactMap { packs.language($0) }.filter { packs.status($0.pack) == .ready }
            .map { .init(code: $0.code, model: packs.file($0.pack)) }
    }

    // MARK: Dictation

    private func handle(_ a: ShortcutAction) {
        if paused, a == .start { return keys.reset() }
        switch a {
        case .start: begin(handsFree: false)
        case .lock: if case .listening = phase { phase = .listening(handsFree: true) }
        case .finish: finish()
        case .cancel: cancel()
        }
    }

    /// The microphone button in the window and the menu bar item.
    func toggle() {
        if case .listening = phase { keys.reset(); finish() } else { begin(handsFree: true) }
    }

    private func begin(handsFree: Bool) {
        switch phase { case .listening, .thinking: return keys.reset(); default: break }
        guard micAllowed else {
            keys.reset()
            show("Parrot needs the microphone")
            return askForMic()
        }
        let choices = choices
        guard !choices.isEmpty else { keys.reset(); return show("Pick a language in Settings first") }
        metering = false
        run += 1
        let me = run
        partial = ""
        levels = Array(repeating: 0, count: Self.barCount)

        // The microphone goes first: every moment spent on anything else is a moment of speech lost.
        if preview {
            engine.beginLive(choices, dictionary: words.joined(separator: ", ")) { [weak self] t in
                Task { @MainActor in if let self, self.run == me, case .listening = self.phase { self.partial = t } }
            }
        }
        recorder.start(onAudio: { [engine, preview] in if preview { engine.feed($0) } },
                       onLevels: { [weak self] new in Task { @MainActor in if self?.run == me { self?.push(new) } } },
                       onFailure: { [weak self] m in Task { @MainActor in
                           guard let self, self.run == me else { return }
                           self.keys.reset(); self.engine.cancelLive(); self.show(m)
                       } })
        phase = .listening(handsFree: handsFree)
        if handsFree { keys.enterHandsFree() }
        if sounds { Sound.play("start") }
        limit = Task { [weak self] in   // a forgotten hands-free session ends by itself
            try? await Task.sleep(for: .seconds(15 * 60))
            if !Task.isCancelled, self?.run == me { self?.keys.reset(); self?.finish() }
        }
    }

    // MARK: Onboarding meter

    /// Moves the bars with the voice. Nothing is kept or transcribed.
    func startMeter() {
        guard micAllowed, !metering, phase == .idle, !Home.isTest else { return }
        metering = true
        recorder.start(onAudio: { _ in }, onLevels: { [weak self] new in Task { @MainActor in if self?.metering == true { self?.push(new) } } },
                       onFailure: { [weak self] m in Task { @MainActor in self?.metering = false; self?.show(m) } })
    }
    func stopMeter() {
        guard metering else { return }
        metering = false
        recorder.stop(tail: 0) { _ in }
        levels = Array(repeating: 0, count: Self.barCount)
    }

    private func push(_ new: [Float]) { levels = Array((levels + new).suffix(Self.barCount)) }

    func cancel() {
        guard case .listening = phase else { return }
        limit?.cancel(); run += 1
        keys.reset(); engine.cancelLive()
        recorder.stop(tail: 0) { _ in }
        phase = .idle
    }

    private func finish() {
        guard case .listening = phase else { return }
        limit?.cancel()
        phase = .thinking
        if sounds { Sound.play("stop") }
        recorder.stop { samples in Task { @MainActor in self.transcribe(samples) } }
    }

    func transcribe(_ samples: [Float]) {
        let me = run
        engine.transcribe(samples, choices, dictionary: words.joined(separator: ", ")) { r in
            Task { @MainActor in if self.run == me { self.deliver(r, samples) } }
        }
    }

    private func deliver(_ result: Result<SpeechEngine.Result, Error>, _ samples: [Float]) {
        switch result {
        case .failure(let e): show(e.localizedDescription)
        case .success(let r):
            let text = fillers && r.code == "en" ? Transcript.removingFillers(r.text) : r.text
            guard !text.isEmpty else { return show("Didn’t catch that") }
            let front = NSWorkspace.shared.frontmostApplication
            let own = front == nil || front?.processIdentifier == getpid() || Home.isTest
            var delivery = Dictation.Delivery.kept
            if !own {
                if Paster.allowed {
                    Paster.paste(text + (Transcript.needsTrailingSpace(r.code) ? " " : ""))
                    delivery = .pasted
                } else { Paster.copy(text); delivery = .copied }
            }
            history.add(Dictation(text: text, code: r.code, seconds: Double(samples.count) / Wave.rate,
                                  appID: own ? History.notes : front!.bundleIdentifier ?? front!.localizedName ?? "app",
                                  appName: own ? "Note" : front!.localizedName ?? "App",
                                  delivery: delivery, bars: Wave.bars(samples, count: 44), hasAudio: false),
                        samples: keepAudio ? samples : nil)
            if delivery == .copied { show("Press ⌘V to paste") } else { flash(.done, 1.0) }
        }
    }

    private func show(_ message: String) { flash(.message(message), 2.4) }

    private func flash(_ p: Phase, _ seconds: Double) {
        run += 1
        let me = run
        phase = p
        Task { try? await Task.sleep(for: .seconds(seconds)); if self.run == me { self.phase = .idle } }
    }

    /// Test runs only: pretends about permissions.
    func pose(mic: Bool, typing: Bool) { posed = true; micAllowed = mic; pasteAllowed = typing }

    /// Test runs only: puts the interface in a given state for a screenshot.
    func pose(_ p: Phase, levels l: [Float]? = nil, partial t: String = "") { phase = p; if let l { levels = l }; partial = t }
}

/// Two short, soft notes, made here so no sound files are needed.
@MainActor enum Sound {
    private static var players: [String: AVAudioPlayer] = [:]
    static func play(_ name: String) {
        if players[name] == nil {
            let notes: [Double] = name == "start" ? [587, 880] : [880, 587]
            let s: [Float] = (0..<2720).map { i in
                let t = Double(i) / 16_000, half = 1360, f = notes[min(1, i / half)]
                let env = sin(.pi * Double(i % half) / Double(half))
                return Float(sin(2 * .pi * f * t) * env * 0.12)
            }
            let url = FileManager.default.temporaryDirectory.appending(path: "parrot-\(name).wav")
            try? Wave.write(s, to: url)
            players[name] = try? AVAudioPlayer(contentsOf: url)
        }
        players[name]?.currentTime = 0
        players[name]?.play()
    }
}
