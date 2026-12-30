import ParrotCore
import SwiftUI

private struct Card<C: View>: View {
    let title: String
    @ViewBuilder let content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).sans(15, 600)
            content
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).background(Theme.panel, in: .rect(cornerRadius: 20))
    }
}

/// One setting: a picture of what it does, its name and its control.
private struct Tile<C: View>: View {
    let scene: SettingScene
    @ViewBuilder let control: C
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { scene; control.frame(minHeight: 36).padding(.horizontal, 6) }
            .padding(12).background(Theme.panel, in: .rect(cornerRadius: 22))
    }
}

private struct SwitchTile: View {
    let title: String, kind: SettingScene.Kind
    @Binding var on: Bool
    var body: some View {
        Tile(scene: SettingScene(kind: kind, on: on)) {
            Toggle(isOn: $on) { Text(title).sans(14.5, 600).frame(maxWidth: .infinity, alignment: .leading) }
                .toggleStyle(.switch).tint(Theme.accent)
        }
    }
}

struct ShortcutPicker: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Segmented(options: Trigger.allCases.map { ($0, $0.label) }, value: $model.trigger)
            KeyWarnings()
        }
    }
}

/// Says so when something else reacts to the chosen key.
struct KeyWarnings: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if model.trigger == .fn, model.wisprRunning {
            note("Quit Wispr Flow or pick another key, because it may be using fn too")
        }
        if model.trigger == .fn, model.fnKeyBusy {
            note("Set “Press 🌐 key to” to Do Nothing so macOS leaves fn alone")
            Button("Open Keyboard settings") { model.openSettings("com.apple.Keyboard-Settings.extension") }.buttonStyle(Pill(kind: .second, height: 32))
        }
    }
    private func note(_ s: String) -> some View {
        Text(s).sans(13, 500, Theme.ink2).fixedSize(horizontal: false, vertical: true)
    }
}

/// A page with a title and white cards.
private struct Page<C: View>: View {
    let title: String
    @ViewBuilder let content: C
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(title).sans(24, 600).tracking(-0.4).padding(.horizontal, 4).padding(.bottom, 8)
                content
            }
            .padding(.horizontal, 32).padding(.top, 56).padding(.bottom, 40).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Page(title: "Settings") {
            LazyVGrid(columns: [GridItem(spacing: 14), GridItem()], spacing: 14) {
                Tile(scene: SettingScene(kind: .talk(model.trigger.label))) {
                    Segmented(options: Trigger.allCases.map { ($0, $0.label) }, value: $model.trigger)
                        .frame(maxWidth: .infinity).accessibilityElement(children: .contain).accessibilityLabel("Talk key")
                }
                SwitchTile(title: "Show words as you speak", kind: .preview, on: $model.preview)
                SwitchTile(title: "Leave out English “um” and “uh”", kind: .fillers, on: $model.fillers)
                SwitchTile(title: "Play a sound at start and end", kind: .sounds, on: $model.sounds)
                SwitchTile(title: "Keep recordings on this Mac", kind: .recordings, on: $model.keepAudio)
                SwitchTile(title: "Open at login", kind: .login, on: Binding(get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
            }
            VStack(alignment: .leading, spacing: 10) { KeyWarnings() }.padding(.horizontal, 6)
        }
    }
}

struct LanguagesView: View {
    var body: some View {
        Page(title: "Languages") { LanguagesCard() }
    }
}

struct WordsView: View {
    @EnvironmentObject var model: AppModel
    @State private var word = ""
    var body: some View {
        Page(title: "Dictionary") {
            Card(title: "Names and terms Parrot should listen for") {
                if !model.words.isEmpty {
                    Flow { ForEach(model.words, id: \.self) { w in
                        HStack(spacing: 4) {
                            Text(w).sans(13, 600)
                            Button { model.words.removeAll { $0 == w } } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.ink2).frame(width: 18, height: 18).contentShape(.rect)
                            }.buttonStyle(.plain).accessibilityLabel("Remove \(w)")
                        }
                        .padding(.leading, 12).padding(.trailing, 6).frame(height: 30).background(Theme.soft, in: .capsule)
                    } }
                }
                HStack {
                    TextField("Add a name or term", text: $word).textFieldStyle(.plain).sans(14).onSubmit(addWord)
                        .padding(.horizontal, 14).frame(height: 38)
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.ink2.opacity(0.6), lineWidth: 1) }
                    Button("Add word", action: addWord).buttonStyle(Pill(height: 38)).disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func addWord() {
        let w = word.trimmingCharacters(in: .whitespaces)
        if !w.isEmpty, !model.words.contains(w) { model.words.append(w) }
        word = ""
    }
}

private struct LanguagesCard: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var packs: PackStore
    @State private var query = ""
    @State private var adding = false
    init() { packs = (NSApp.delegate as! AppDelegate).model.packs }

    private var found: [Language] {
        packs.languages.filter { !model.codes.contains($0.code) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) }
    }

    var body: some View {
        Card(title: model.codes.count > 1 ? "Parrot hears which one you’re speaking" : "Add another language and Parrot tells them apart") {
            VStack(spacing: 0) {
                ForEach(model.codes, id: \.self) { code in
                    if let l = packs.language(code) {
                        HStack(spacing: 10) {
                            Text(l.name).sans(14, 600)
                            if code == model.codes.first, model.codes.count > 1 {
                                Text("First choice").sans(12, 600, Theme.accent).padding(.horizontal, 9).frame(height: 22).background(Theme.selected, in: .capsule)
                            }
                            Spacer()
                            state(l)
                            if code != model.codes.first {
                                Button("Make first") { model.codes = [code] + model.codes.filter { $0 != code } }.buttonStyle(Pill(kind: .quiet, height: 30))
                            }
                            if model.codes.count > 1 { IconButton(symbol: "xmark", label: "Remove \(l.name)", size: 26) { model.codes.removeAll { $0 == code } } }
                        }
                        .frame(height: 42).overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                    }
                }
            }
            if adding {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Theme.ink2)
                    TextField("Find a language", text: $query).textFieldStyle(.plain).sans(14)
                }
                .padding(.horizontal, 12).frame(height: 36).background(Theme.soft, in: .capsule)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(found) { l in
                            HStack {
                                Text(l.name).sans(14)
                                Spacer()
                                Button(packs.status(l.pack) == .ready ? "Add" : "Add, \(l.pack.size / 1_000_000) MB") {
                                    model.codes.append(l.code); packs.download(l.pack)
                                }
                                .buttonStyle(Pill(kind: .quiet, height: 32)).accessibilityLabel("Add \(l.name)")
                            }
                            .frame(height: 38)
                        }
                    }
                }
                .frame(height: 200)
            }
            Button(adding ? "Done" : "Add language") { withAnimation(Theme.ease) { adding.toggle() }; query = "" }.buttonStyle(Pill(kind: .second, height: 34))
        }
    }

    @ViewBuilder private func state(_ l: Language) -> some View {
        switch packs.status(l.pack) {
        case .ready: EmptyView()
        case .downloading(let p):
            ProgressView(value: p).tint(Theme.accent).frame(width: 90)
            Text("\(Int(p * 100))%").sans(12.5, 500, Theme.ink2).monospacedDigit()
        case .missing, .failed:
            if case .failed(let m) = packs.status(l.pack) { Text(m).sans(12.5, 500, Theme.bad).lineLimit(1).help(m) }
            Button("Download, \(l.pack.size / 1_000_000) MB") { packs.download(l.pack) }.buttonStyle(Pill(kind: .second, height: 30))
        }
    }
}

/// Wraps chips onto new lines.
struct Flow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(subviews, proposal.width ?? 400).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(subviews, b.width).points) { v.place(at: .init(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) }
    }
    private func place(_ s: Subviews, _ width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, points: [CGPoint] = []
        for v in s {
            let z = v.sizeThatFits(.unspecified)
            if x > 0, x + z.width > width { x = 0; y += 38 }
            points.append(.init(x: x, y: y)); x += z.width + 8
        }
        return (points, .init(width: width, height: s.isEmpty ? 0 : y + 30))
    }
}
