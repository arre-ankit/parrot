import SwiftUI

/// A small looping picture of what one setting does. It plays the off version when the setting is off.
struct SettingScene: View {
    enum Kind { case talk(String), preview, fillers, sounds, recordings, login }
    let kind: Kind
    var on = true
    var at: Double?      // one fixed moment, for pictures
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: still)) { t in
            Canvas { ctx, size in
                let p = at ?? (still ? 0.66 : (t.date.timeIntervalSinceReferenceDate / 4.5).truncatingRemainder(dividingBy: 1))
                draw(ctx, size, p)
            }
        }
        .frame(height: 124).background(Theme.soft, in: .rect(cornerRadius: 14)).clipShape(.rect(cornerRadius: 14))
        .accessibilityHidden(true)
    }

    // MARK: Pieces

    /// 0 before a, 1 after b, eased between.
    private func ramp(_ p: Double, _ a: Double, _ b: Double) -> Double {
        let x = min(1, max(0, (p - a) / (b - a)))
        return x * x * (3 - 2 * x)
    }
    /// Rises at a, falls at b.
    private func pulse(_ p: Double, _ a: Double, _ b: Double, _ e: Double = 0.05) -> Double { ramp(p, a, a + e) * (1 - ramp(p, b, b + e)) }

    private func box(_ c: GraphicsContext, _ mid: CGPoint, _ w: Double, _ h: Double, _ r: Double, _ color: Color) {
        c.fill(Path(roundedRect: .init(x: mid.x - w / 2, y: mid.y - h / 2, width: w, height: h), cornerRadius: r), with: .color(color))
    }
    private func bars(_ c: GraphicsContext, _ mid: CGPoint, count: Int, step: Double, height: Double, loud: Double, _ p: Double, _ color: Color) {
        for i in 0..<count {
            let v = abs(sin(p * 34 + Double(i) * 1.3)) * 0.75 + 0.25
            box(c, .init(x: mid.x + (Double(i) - Double(count - 1) / 2) * step, y: mid.y), 3.5, max(3.5, height * v * loud), 1.75, color)
        }
    }
    private func pill(_ c: GraphicsContext, _ mid: CGPoint, _ p: Double, loud: Double) {
        face(c, mid, 104, 32, 16)
        head(c, .init(x: mid.x - 33, y: mid.y), 22, open: loud * abs(sin(p * 40)))
        bars(c, .init(x: mid.x + 15, y: mid.y), count: 9, step: 7, height: 17, loud: loud, p, Theme.accent)
    }
    /// White with a thin edge, like the pill on screen.
    private func face(_ c: GraphicsContext, _ mid: CGPoint, _ w: Double, _ h: Double, _ r: Double) {
        box(c, mid, w + 2, h + 2, r + 1, Theme.edge)
        box(c, mid, w, h, r, Theme.panel)
    }
    private func head(_ c: GraphicsContext, _ mid: CGPoint, _ width: Double, open: Double) {
        c.withCGContext { g in
            let k = width / 118
            g.translateBy(x: mid.x, y: mid.y); g.scaleBy(x: k, y: k); g.translateBy(x: -63, y: -31)
            ParrotArt.drawHead(g, ParrotArt.blue, open: open)
        }
    }
    private func words(_ s: String, _ size: CGFloat, _ color: Color, _ weight: CGFloat = 500) -> Text {
        Text(s).font(Fonts.sans(size, weight)).foregroundStyle(color)
    }
    private func parrot(_ c: GraphicsContext, _ at: CGPoint, _ scale: CGFloat, open: CGFloat) {
        var c = c
        c.translateBy(x: at.x, y: at.y); c.scaleBy(x: scale, y: scale)
        c.withCGContext { ParrotArt.drawHead($0, ParrotArt.blue, open: open) }
    }

    // MARK: Scenes

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, _ p: Double) {
        let w = size.width, mid = CGPoint(x: w / 2, y: size.height / 2)
        switch kind {
        case .talk(let key):
            // Hold the key, the bars move; let go, the words land.
            let down = pulse(p, 0.10, 0.50, 0.04), x = w * 0.17
            box(ctx, .init(x: x, y: mid.y + 5), 70, 48, 13, Theme.mute)
            box(ctx, .init(x: x, y: mid.y - 2 + 6 * down), 70, 48, 13, down > 0.5 ? Theme.accent : Theme.ink)
            ctx.draw(words(key, 14, .white, 600), at: .init(x: x, y: mid.y - 2 + 6 * down))
            bars(ctx, .init(x: w * 0.42, y: mid.y), count: 5, step: 8, height: 40, loud: down, p, down > 0.05 ? Theme.accent : Theme.mute)
            box(ctx, .init(x: w * 0.76, y: mid.y), w * 0.38, 40, 12, Theme.panel)
            let line = "Hello there", n = Int(Double(line.count) * ramp(p, 0.55, 0.66) * (p > 0.97 ? 0 : 1)), left = w * 0.57 + 13
            let typed = ctx.resolve(words(String(line.prefix(n)), 14.5, Theme.ink))
            ctx.draw(typed, at: .init(x: left, y: mid.y), anchor: .leading)
            let end = n == 0 ? 0 : typed.measure(in: size).width
            if Int(p * 9) % 2 == 0 || (p > 0.55 && p < 0.7) { box(ctx, .init(x: left + end + 2, y: mid.y), 1.6, 18, 0.8, Theme.accent) }

        case .preview:
            var c = ctx
            c.opacity = pulse(p, 0.02, 0.92)
            guard on else { pill(c, mid, p, loud: 1); return }
            pill(c, .init(x: mid.x, y: 91), p, loud: 1)
            let all = ["Book", "the", "train", "to", "Lisbon"], n = min(all.count, Int((p - 0.1) / 0.11))
            guard n > 0 else { return }
            let t = c.resolve(words(all.prefix(n).joined(separator: " "), 14.5, Theme.ink)), tw = t.measure(in: size).width
            face(c, .init(x: mid.x, y: 46), tw + 28, 34, 14)
            c.draw(t, at: .init(x: mid.x, y: 46))

        case .fillers:
            // The um and uh are struck through, then the gap closes.
            let gone = on ? ramp(p, 0.42, 0.56) : 0, strike = on ? ramp(p, 0.16, 0.28) : 0
            let faint = on ? 1 - ramp(p, 0.34, 0.42) : 1
            var ctx = ctx
            if on { ctx.opacity = ramp(p, 0, 0.05) * (1 - ramp(p, 0.95, 1)) }
            let parts: [(String, Bool)] = [("Um,", true), (gone > 0.5 ? "Let’s" : "let’s", false), ("uh", true), ("meet", false), ("at", false), ("noon", false)]
            let drawn = parts.map { ctx.resolve(words($0.0, 18, $0.1 ? Theme.ink2 : Theme.ink, 600)) }, gap = 6.0
            let widths = zip(parts, drawn).map { ($1.measure(in: size).width + gap) * ($0.1 ? 1 - gone : 1) }
            var x = mid.x - (widths.reduce(0, +) - gap) / 2
            for i in parts.indices {
                var c = ctx
                if parts[i].1 {
                    c.opacity *= faint
                    let full = drawn[i].measure(in: size).width
                    if strike > 0 { box(c, .init(x: x + full * strike / 2, y: mid.y + 1), full * strike, 2, 1, Theme.accent) }
                }
                c.draw(drawn[i], at: .init(x: x, y: mid.y), anchor: .leading)
                x += widths[i]
            }

        case .sounds:
            // One note as you start and one as you finish.
            let first = on ? pulse(p, 0.10, 0.26) : 0, last = on ? pulse(p, 0.60, 0.76) : 0
            parrot(ctx, .init(x: mid.x - 48, y: mid.y - 26), 0.74, open: max(first, last))
            for (start, up) in [(0.12, 26.0), (0.62, 34.0)] where on {
                let t = (p - start) / 0.3
                guard t > 0, t < 1 else { continue }
                var c = ctx
                c.opacity = min(1, t * 6) * (1 - ramp(t, 0.6, 1))
                c.draw(Text(Image(systemName: "music.note")).font(.system(size: 21, weight: .semibold)).foregroundStyle(Theme.accent),
                       at: .init(x: mid.x + 56 + 16 * t, y: mid.y + 4 - up * t))
            }

        case .recordings:
            // Kept: it plays back. Not kept: it fades away.
            let left = on ? 1 : (1 - ramp(p, 0.3, 0.55)) * ramp(p, 0, 0.06)
            var c = ctx
            c.opacity = on ? 1 : 0.15 + 0.85 * left
            let rw = min(236, w - 40), x = mid.x - rw / 2
            box(c, mid, rw, 54, 16, Theme.panel)
            c.fill(Path(ellipseIn: .init(x: x + 11, y: mid.y - 16, width: 32, height: 32)), with: .color(on ? Theme.ink : Theme.mute))
            c.draw(Text(Image(systemName: on ? "pause.fill" : "play.fill")).font(.system(size: 12)).foregroundStyle(.white), at: .init(x: x + 27, y: mid.y))
            let n = Int((rw - 66) / 7)
            for i in 0..<n {
                let v = abs(sin(Double(i) * 0.9) * 0.6 + sin(Double(i) * 2.3) * 0.4)
                box(c, .init(x: x + 56 + Double(i) * 7, y: mid.y), 3.5, max(3.5, 30 * v * left), 1.75,
                    on && Double(i) < p * Double(n) ? Theme.accent : Theme.mute)
            }

        case .login:
            // The Mac opens, Parrot opens with it, and the voice pill is ready to listen.
            let lid = 0.05 + 0.95 * ramp(p, 0.05, 0.26) * (1 - ramp(p, 0.94, 1)), wake = ramp(p, 0.24, 0.34) * (1 - ramp(p, 0.90, 0.95))
            let hinge = CGPoint(x: mid.x, y: 104)
            var c = ctx
            c.translateBy(x: hinge.x, y: hinge.y); c.scaleBy(x: 1 + 0.07 * (1 - lid), y: lid)
            let shell = CGRect(x: -74, y: -88, width: 148, height: 88), glass = shell.insetBy(dx: 5, dy: 5)
            c.fill(Path(roundedRect: shell, cornerRadius: 9), with: .color(Theme.ink))
            var s = c
            s.clip(to: Path(roundedRect: glass, cornerRadius: 5)); s.opacity = wake
            s.fill(Path(glass), with: .linearGradient(Gradient(colors: [Theme.ice, Theme.mute]), startPoint: glass.origin, endPoint: .init(x: glass.maxX, y: glass.maxY)))
            s.fill(Path(CGRect(x: glass.minX, y: glass.minY, width: glass.width, height: 8)), with: .color(.white.opacity(0.75)))
            if on {
                let pop = ramp(p, 0.36, 0.45), rise = ramp(p, 0.48, 0.57), talk = pulse(p, 0.57, 0.86)
                if pop > 0 {
                    let size = 0.4 * (0.6 + 0.4 * pop + 0.08 * sin(pop * .pi))
                    s.opacity = wake * pop
                    parrot(s, .init(x: -59 * size, y: -52 - 32 * size), size, open: talk * (0.35 + 0.65 * abs(sin(p * 40))))
                }
                if rise > 0 {
                    s.opacity = wake * rise
                    let at = CGPoint(x: 0, y: -18 + 14 * (1 - rise))
                    face(s, at, 66, 19, 9.5)
                    bars(s, at, count: 8, step: 5.6, height: 12, loud: 0.15 + 0.85 * talk, p, Theme.accent)
                }
            }
            box(ctx, .init(x: hinge.x, y: hinge.y + 3), 184, 7, 3.5, Theme.mute)
            box(ctx, .init(x: hinge.x, y: hinge.y + 1), 34, 3, 1.5, Theme.ink2.opacity(0.5))
        }
    }
}
