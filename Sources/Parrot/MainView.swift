import AVFoundation
import ParrotCore
import SwiftUI

enum Pane: Hashable { case home, insights, words, languages, settings, setup }

@MainActor final class Router: ObservableObject {
    @Published var pane: Pane = .home
    @Published var step: Step = .welcome
    @Published var open: UUID?      // the dictation shown in full
    @Published var fixing: UUID?    // the dictation being corrected

    /// Opens onboarding at the first thing still missing.
    func finishSetup(_ model: AppModel) { step = model.micAllowed ? .type : .hear; pane = .setup }
}

struct MainView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var router: Router
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Group {
            if router.pane == .setup { Onboarding() } else { app }
        }
        .scrollIndicators(.never)   // even when macOS is set to always show scroll bars
        .ignoresSafeArea().frame(minWidth: 1040, minHeight: 700)
    }

    private var app: some View {
        HStack(spacing: 0) {
            if model.sidebar { Sidebar().transition(.move(edge: .leading).combined(with: .opacity)) }
            ZStack(alignment: .top) {
                Theme.ground
                switch router.pane {
                case .home, .setup: HomeView()
                case .insights: InsightsView()
                case .words: WordsView()
                case .languages: LanguagesView()
                case .settings: SettingsView()
                }
                // Text fades out under the top edge instead of being cut.
                LinearGradient(colors: [Theme.ground, Theme.ground.opacity(0)], startPoint: .init(x: 0.5, y: model.sidebar ? 0.1 : 0.6), endPoint: .bottom)
                    .frame(height: model.sidebar ? 34 : 60).allowsHitTesting(false)
            }
            .clipShape(.rect(cornerRadius: model.sidebar ? 22 : 0))
            .padding(model.sidebar ? .init(top: 10, leading: 0, bottom: 10, trailing: 10) : .init())
        }
        .background(Theme.side)
        .overlay(alignment: .topLeading) {
            IconButton(symbol: "sidebar.left", label: model.sidebar ? "Hide sidebar" : "Show sidebar", size: 32) { model.sidebar.toggle() }
                .padding(.leading, 80)
        }
        .animation(still ? nil : Theme.ease, value: model.sidebar)
    }
}

// MARK: Home

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var router: Router
    @ObservedObject private var history: History
    @StateObject private var player = Player()
    @State private var query = ""
    @State private var doomed: Dictation?

    init() { history = (NSApp.delegate as! AppDelegate).model.history }

    private var days: [(day: Date, list: [Dictation])] {
        let found = query.isEmpty ? history.items : history.items.filter { $0.text.localizedCaseInsensitiveContains(query) }
        return Dictionary(grouping: found) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }.map { ($0.key, $0.value.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            main
            if !history.items.isEmpty { Aside(items: history.items).frame(width: 164).padding(.top, 56).padding(.trailing, 32) }
        }
        .frame(maxWidth: 1120).frame(maxWidth: .infinity)
        .confirmationDialog("Delete “\(String((doomed?.text ?? "").prefix(50)))”?", isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } })) {
            Button("Delete", role: .destructive) { if let d = doomed { player.stop(); history.delete([d]) } }
        } message: { Text("The text and its recording can’t be recovered") }
    }

    private var main: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if history.items.isEmpty {
                    Text("Say it and Parrot types it at your cursor").foregroundStyle(Theme.ink)
                        .font(Fonts.sans(30, 600)).padding(.horizontal, 4).padding(.bottom, 30)
                }
                if !model.micAllowed || !model.pasteAllowed { reminder.padding(.bottom, 16) }
                PromptBox()
                if !history.items.isEmpty {
                    HStack {
                        Text("What you said").sans(17, 600)
                        Spacer()
                        search
                    }
                    .padding(.top, 40).padding(.horizontal, 4)
                    if days.isEmpty {
                        Text("No dictation contains “\(query)”").sans(14, 400, Theme.ink2)
                            .frame(maxWidth: .infinity).padding(40)
                    }
                    ForEach(days, id: \.day) { day, list in
                        Text(Self.name(day)).sans(13, 600, Theme.ink2).padding(.top, 20).padding(.bottom, 8).padding(.leading, 4)
                        VStack(spacing: 0) {
                            ForEach(list) { d in
                                if d.id != list.first?.id { Rectangle().fill(Theme.line).frame(height: 1) }
                                DictationRow(d: d, player: player) { doomed = d }
                            }
                        }
                        .background(Theme.panel).clipShape(.rect(cornerRadius: 20))
                    }
                }
            }
            .padding(.horizontal, 32).padding(.top, 56).padding(.bottom, 48)
        }
    }

    /// Only while something is missing: what does not work yet, and the way to fix it.
    private var reminder: some View {
        HStack {
            Text(model.micAllowed ? "Parrot can’t type for you yet" : "Parrot can’t hear you yet").sans(15, 600)
            Spacer()
            Button("Finish setup") { router.finishSetup(model) }.buttonStyle(Pill(height: 38))
        }
        .padding(.leading, 20).padding(.trailing, 10).frame(height: 58).background(Theme.panel, in: .rect(cornerRadius: 20))
    }

    private var search: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink2)
            TextField("Search", text: $query).textFieldStyle(.plain).sans(13.5)
        }
        .padding(.horizontal, 13).frame(width: 210, height: 34).background(Theme.panel, in: .capsule)
    }

    private static func name(_ d: Date) -> String {
        if Calendar.current.isDateInToday(d) { return "Today" }
        if Calendar.current.isDateInYesterday(d) { return "Yesterday" }
        return d.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

/// Two small numbers beside the dictations. The rest is in Insights.
private struct Aside: View {
    let items: [Dictation]
    @State private var data = Insights([])
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            stat(data.total, data.total == 1 ? "word spoken" : "words spoken")
            Rectangle().fill(Theme.line).frame(height: 1)
            stat(data.streak, "day streak")
        }
        .padding(20).background(Theme.panel, in: .rect(cornerRadius: 20))
        .onAppear(perform: count).onChange(of: items) { _, _ in count() }
    }
    private func count() { data = Insights(items.map { ($0.date, $0.text) }) }
    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(n.formatted()).font(Fonts.figure(42)).tracking(-0.4).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.5)
            Text(label).sans(13.5, 500, Theme.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// Story's prompt box, for speaking instead of typing.
struct PromptBox: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let listening = if case .listening = model.phase { true } else { false }
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if listening { Text(model.partial.isEmpty ? "Listening…" : model.partial).foregroundStyle(model.partial.isEmpty ? Theme.ink2 : Theme.ink) }
                else if model.phase == .thinking { Text("Writing it down…").foregroundStyle(Theme.ink2) }
                else { Text("Talk, and keep it here as a note").foregroundStyle(Theme.ink2) }
            }
            .font(Fonts.sans(18)).lineSpacing(4).lineLimit(4).truncationMode(.head)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading).padding(.horizontal, 14).padding(.top, 12)

            HStack(spacing: 10) {
                if listening {
                    Bars(values: model.levels, on: Theme.accent, off: Theme.accent).frame(width: 120, height: 24).padding(.leading, 14)
                        .animation(.linear(duration: 0.08), value: model.levels)
                } else {
                    HStack(spacing: 6) {
                        Text("In any other app, hold")
                        Text(model.trigger.label).font(Fonts.sans(12.5, 600)).foregroundStyle(Theme.ink)
                            .padding(.horizontal, 8).frame(height: 24).background(Theme.ground, in: .rect(cornerRadius: 7))
                        Text("and talk")
                    }
                    .sans(14, 400, Theme.ink2).padding(.leading, 14)
                }
                Spacer()
                if listening { Button("Cancel") { model.cancel() }.buttonStyle(Pill(kind: .quiet, height: 46)) }
                RoundButton(symbol: listening ? "checkmark" : "mic.fill", label: listening ? "Finish note" : "Record a note", on: listening) { model.toggle() }
                    .disabled(model.phase == .thinking)
            }
        }
        .padding(8).background(Theme.panel, in: .rect(cornerRadius: 26))
        .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(listening ? Theme.accent : Theme.edge, lineWidth: listening ? 2 : 1) }
        .shadow(color: Theme.accent.opacity(0.16), radius: 26, y: 16)
        .animation(Theme.fast, value: listening)
    }

    private struct RoundButton: View {
        let symbol: String, label: String, on: Bool
        let action: () -> Void
        @State private var over = false
        var body: some View {
            Button(action: action) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 46, height: 46).background(on || over ? Theme.accent : Theme.ink, in: .circle)
            }
            .buttonStyle(.plain).onHover { over = $0 }.animation(Theme.fast, value: over).help(label).accessibilityLabel(label)
        }
    }
}

/// One dictation: copy it, fix it, or click it for the recording.
struct DictationRow: View {
    let d: Dictation
    @ObservedObject var player: Player
    let delete: () -> Void
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var router: Router
    @State private var over = false
    @State private var copied = false

    var body: some View {
        let open = router.open == d.id, fixing = router.fixing == d.id
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Text(d.date.formatted(date: .omitted, time: .shortened)).sans(13, 400, Theme.ink2).monospacedDigit()
                    .frame(width: 62, alignment: .leading).padding(.top, 6)
                if fixing {
                    FixForm(d: d) { router.fixing = nil }
                } else {
                    Button { withAnimation(Theme.ease) { router.open = open ? nil : d.id } } label: {
                        Text(d.text).sans(15).lineSpacing(3).lineLimit(open ? nil : 3).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityHint(open ? "Closes this dictation" : "Shows the recording")
                    HStack(spacing: 2) {
                        IconButton(symbol: "pencil", label: "Fix the text") { router.fixing = d.id }
                        copyButton
                    }
                }
            }
            if open, !fixing { recording.padding(.leading, 76) }
        }
        .padding(.leading, 20).padding(.trailing, 14).padding(.vertical, 12)
        .background(open || fixing ? Theme.selected : over ? Theme.soft : .clear)
        .onHover { over = $0 }.animation(Theme.fast, value: over)
        .contextMenu {
            Button("Copy text", action: copy); Button("Fix the text") { router.fixing = d.id }
            Button("Delete…", role: .destructive, action: delete)
        }
    }

    private func copy() {
        Paster.copy(d.text); copied = true
        Task { try? await Task.sleep(for: .seconds(1.4)); copied = false }
    }

    /// Says so when it has copied, and keeps its place while it does.
    private var copyButton: some View {
        IconButton(symbol: "doc.on.doc", label: "Copy text", action: copy).opacity(copied ? 0 : 1)
            .overlay(alignment: .trailing) {
                if copied {
                    HStack(spacing: 5) {
                        Tick().stroke(.white, style: .init(lineWidth: 1.8, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 9)
                        Text("Copied").font(Fonts.sans(12.5, 600)).foregroundStyle(.white)
                    }
                    .fixedSize().padding(.horizontal, 11).frame(height: 30).background(Theme.ink, in: .capsule).transition(.opacity)
                }
            }
            .animation(Theme.fast, value: copied)
    }

    private var recording: some View {
        let playing = player.id == d.id
        return HStack(spacing: 10) {
            if d.hasAudio {
                Button { player.toggle(d, model.history.audioURL(d)) } label: {
                    Image(systemName: playing && player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 13)).foregroundStyle(.white)
                        .frame(width: 36, height: 36).background(Theme.ink, in: .circle)
                }
                .buttonStyle(.plain).accessibilityLabel(playing && player.isPlaying ? "Pause" : "Play recording")
                Bars(values: d.bars, progress: playing ? player.progress : 1, on: Theme.accent, off: Theme.mute).frame(maxWidth: 190).frame(height: 26)
            }
            Text(Duration.seconds(d.seconds).formatted(.time(pattern: .minuteSecond)) + (d.code == model.codes.first ? "" : ", " + Catalog.name(d.code)))
                .sans(13, 500, Theme.ink2).monospacedDigit()
            Spacer()
            Button("Delete", action: delete).buttonStyle(Pill(kind: .danger, height: 34))
        }
    }
}

/// Correct what was heard, and choose which of the new words to listen for from now on.
private struct FixForm: View {
    let d: Dictation
    let close: () -> Void
    @EnvironmentObject var model: AppModel
    @State private var text: String
    @State private var flipped: Set<String> = []    // words whose suggestion the person changed
    @FocusState private var focused: Bool

    init(d: Dictation, close: @escaping () -> Void) { self.d = d; self.close = close; _text = State(initialValue: d.text) }

    private var words: [String] {
        Array(Transcript.newWords(from: d.text, to: text).filter { !model.words.contains($0) }.prefix(8))
    }
    /// Names and terms are worth learning; ordinary dictionary words are not, unless asked.
    private func learns(_ w: String) -> Bool {
        let unusual = NSSpellChecker.shared.checkSpelling(of: w.lowercased(), startingAt: 0).location != NSNotFound
        return unusual != flipped.contains(w)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("What you said", text: $text, axis: .vertical).textFieldStyle(.plain).sans(15).lineSpacing(3).focused($focused)
                .padding(.horizontal, 13).padding(.vertical, 10).background(Theme.panel, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 1.5) }
                .onSubmit(save).onExitCommand(perform: close)
            if !words.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Listen for these next time?").sans(13, 600)
                    Flow { ForEach(words, id: \.self) { w in chip(w) } }
                }
            }
            HStack(spacing: 6) {
                Button("Save fix", action: save).buttonStyle(Pill(height: 36)).disabled(clean.isEmpty || clean == d.text)
                Button("Cancel", action: close).buttonStyle(Pill(kind: .quiet, height: 36))
            }
        }
        .padding(.trailing, 6).onAppear { focused = true }
    }

    private func chip(_ w: String) -> some View {
        let on = learns(w)
        return Button { flipped.formSymmetricDifference([w]) } label: {
            HStack(spacing: 6) {
                Image(systemName: on ? "checkmark" : "plus").font(.system(size: 9, weight: .bold))
                Text(w).font(Fonts.sans(13, 600))
            }
            .foregroundStyle(on ? .white : Theme.ink).padding(.horizontal, 12).frame(height: 30)
            .background(on ? Theme.ink : Theme.panel, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func save() {
        guard !clean.isEmpty, clean != d.text else { return close() }
        model.words += words.filter(learns)
        model.history.correct(d.id, clean)
        close()
    }
}

@MainActor final class Player: ObservableObject {
    @Published var id: UUID?
    @Published var progress = 0.0
    @Published var isPlaying = false
    private var audio: AVAudioPlayer?
    private var timer: Timer?

    func toggle(_ d: Dictation, _ url: URL) {
        if id == d.id, let audio {
            if audio.isPlaying { audio.pause(); isPlaying = false } else { audio.play(); isPlaying = true }
            return
        }
        stop()
        guard let a = try? AVAudioPlayer(contentsOf: url) else { return }
        audio = a; id = d.id; isPlaying = true
        a.play()
        timer = .scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let a = self.audio else { return }
                if self.isPlaying, !a.isPlaying { self.stop() } else { self.progress = a.currentTime / max(a.duration, 0.01) }
            }
        }
    }
    func stop() { timer?.invalidate(); audio?.stop(); audio = nil; id = nil; progress = 0; isPlaying = false }
}
