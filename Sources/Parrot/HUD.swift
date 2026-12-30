import AppKit
import SwiftUI

/// The black pill at the bottom of the screen while you dictate. It never takes focus from your app.
@MainActor final class HUD {
    private let panel: NSPanel
    private var hide: Task<Void, Never>?

    init(_ model: AppModel) {
        panel = NSPanel(contentRect: .init(x: 0, y: 0, width: 560, height: 190), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: HUDView().environmentObject(model))
    }

    var view: NSView { panel.contentView! }

    func update(_ phase: Phase) {
        hide?.cancel()
        // Clicks pass through unless there are buttons to press.
        panel.ignoresMouseEvents = phase != .listening(handsFree: true)
        if phase == .idle {
            hide = Task { try? await Task.sleep(for: .seconds(0.4)); if !Task.isCancelled { panel.orderOut(nil) } }
        } else if !panel.isVisible {
            let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
            if let f = screen?.visibleFrame { panel.setFrameOrigin(.init(x: f.midX - 280, y: f.minY + 14)) }
            panel.orderFrontRegardless()
        }
    }
}

struct HUDView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            if case .listening = model.phase, !model.partial.isEmpty {
                Text(tail).font(Fonts.sans(14)).lineSpacing(2).foregroundStyle(.white)
                    .multilineTextAlignment(.leading).lineLimit(3)
                    .padding(.horizontal, 15).padding(.vertical, 10)
                    .background(Theme.ink, in: .rect(cornerRadius: 18))
                    .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.14), lineWidth: 1) }
                    .frame(maxWidth: 440).transition(.opacity)
            }
            if model.phase != .idle {
                pill.transition(still ? .opacity : .scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 6).frame(width: 560, height: 190)
        .animation(still ? nil : Theme.ease, value: model.phase)
        .animation(Theme.fast, value: model.partial.isEmpty)
    }

    /// The newest words, cut at a word boundary.
    private var tail: String {
        guard model.partial.count > 150 else { return model.partial }
        let t = model.partial.suffix(150)
        return "… " + (t.firstIndex(of: " ").map { String(t[t.index(after: $0)...]) } ?? String(t))
    }

    private var pill: some View {
        HStack(spacing: 10) {
            if model.phase == .listening(handsFree: true) {
                round("xmark", "Cancel dictation", Color(white: 0.24)) { model.cancel() }
            }
            switch model.phase {
            case .message(let m):
                Text(m).font(Fonts.sans(13.5, 500)).foregroundStyle(.white).fixedSize().padding(.horizontal, 10)
            case .done:
                DrawnTick().frame(width: 24, height: 20).accessibilityLabel("Done")
            case .thinking:
                Thinking().frame(width: 104, height: 24).accessibilityLabel("Writing it down")
            default:
                Bars(values: model.levels, on: Theme.ice, off: Theme.ice).frame(width: 104, height: 24)
                    .animation(.linear(duration: 0.08), value: model.levels).accessibilityLabel("Listening")
            }
            if model.phase == .listening(handsFree: true) {
                round("checkmark", "Finish dictation", Theme.accent) { model.toggle() }
            }
        }
        .padding(.horizontal, model.phase == .listening(handsFree: true) ? 6 : 14).frame(height: 40)
        .background(Theme.ink, in: .capsule)
        .overlay { Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1) }
    }

    private func round(_ symbol: String, _ label: String, _ fill: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                .frame(width: 28, height: 28).background(fill, in: .circle).contentShape(.circle)
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}

/// The bars settle to dots, with a slow ripple while the final pass runs.
private struct Thinking: View {
    var body: some View {
        TimelineView(.animation) { t in
            let now = t.date.timeIntervalSinceReferenceDate
            Bars(values: (0..<AppModel.barCount).map { Float(max(0, sin(now * 7 - Double($0) * 0.45)) * 0.3 + 0.1) }, on: Theme.ice, off: Theme.ice)
        }
    }
}

private struct DrawnTick: View {
    @State private var p = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Tick().trim(from: 0, to: p).stroke(Theme.ice, style: .init(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            .onAppear { if still { p = 1 } else { withAnimation(.easeOut(duration: 0.35)) { p = 1 } } }
    }
}
