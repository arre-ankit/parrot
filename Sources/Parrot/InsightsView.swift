import ParrotCore
import SwiftUI

/// The parrot's head at any size.
struct ParrotHead: View {
    var open: CGFloat = 0
    var body: some View {
        Canvas { ctx, size in
            ctx.withCGContext { c in
                let s = min(size.width / 118, size.height / 106)
                c.translateBy(x: 0, y: 21 * s); c.scaleBy(x: s, y: s)
                ParrotArt.drawHead(c, ParrotArt.blue, open: open)
            }
        }
        .accessibilityHidden(true)
    }
}

struct InsightsView: View {
    @ObservedObject private var history: History
    @State private var data = Insights([])

    init() { history = (NSApp.delegate as! AppDelegate).model.history }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Insights").sans(24, 600).tracking(-0.4).padding(.horizontal, 4).padding(.bottom, 8)
                if data.total == 0 { empty } else {
                    Plumage(data: data, week: history.week)
                    HeatMap(data: data)
                    HStack(alignment: .top, spacing: 14) { SingingHours(data: data); Favourite(data: data) }
                }
            }
            .padding(.horizontal, 32).padding(.top, 56).padding(.bottom, 40).frame(maxWidth: 1000).frame(maxWidth: .infinity)
        }
        .onAppear(perform: count)
        .onChange(of: history.items) { _, _ in count() }
    }

    private func count() { data = Insights(history.items.map { ($0.date, $0.text) }) }

    private var empty: some View {
        VStack(spacing: 16) {
            ParrotHead().frame(width: 130, height: 118)
            Text("Say something and your parrot will remember it").sans(17, 600)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 70).background(Theme.panel, in: .rect(cornerRadius: 20))
    }
}

/// The one thing a card has to say.
private struct Finding: View {
    let claim: String
    var body: some View {
        Text(claim).sans(16, 600).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
    }
}

private extension View {
    func card() -> some View { padding(24).frame(maxWidth: .infinity, alignment: .topLeading).background(Theme.panel, in: .rect(cornerRadius: 20)) }
}

// MARK: The bird

/// The week as a tail: one feather a day, longer for more talk. Click a feather for that day, or the wing to step through them.
private struct Plumage: View {
    let data: Insights, week: [Day]
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var grow: CGFloat = 0
    @State private var picked: Int?     // the day being asked about
    @State private var width: CGFloat = 900

    var body: some View {
        ZStack(alignment: .topLeading) {
            Bird(week: week, picked: picked, grow: grow)
                .frame(width: 560, height: 470).contentShape(.rect).onTapGesture { pick(Bird.hit($0, week)) }
                .onContinuousHover { if case .active(let p) = $0, Bird.hit(p, week) != .nothing { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() } }
                .scaleEffect(fit, anchor: .topTrailing).frame(width: 560 * fit, height: 470 * fit, alignment: .topTrailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityElement().accessibilityLabel("A parrot whose tail shows the last seven days: "
                    + week.map { "\($0.id.formatted(.dateTime.weekday(.wide))) \($0.words)" }.joined(separator: ", ") + " words")
                .accessibilityValue(picked.map { "\(week[$0].id.formatted(.dateTime.weekday(.wide))), \(week[$0].words) words" } ?? "")
                .accessibilityAdjustableAction { d in
                    picked = d == .increment ? min(6, (picked ?? -1) + 1) : max(0, (picked ?? 7) - 1)
                }
            VStack(alignment: .leading, spacing: 0) {
                Text(data.total.formatted()).font(Fonts.figure(124)).tracking(-2).foregroundStyle(Theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.4).padding(.vertical, -16)
                Text(data.total == 1 ? "word spoken so far" : "words spoken so far").sans(16, 500, Theme.ink2)
            }
            .padding(26)
        }
        .frame(maxWidth: .infinity).background(Theme.panel, in: .rect(cornerRadius: 20))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { if still { grow = 1 } else { withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.9)) { grow = 1 } } }
    }

    /// Smaller in a narrow window, so the tail never reaches the words.
    private var fit: CGFloat { min(1, max(0.7, (width - 250) / 560)) }

    private func pick(_ hit: Bird.Hit) {
        picked = switch hit {
        case .feather(let i): picked == i ? nil : i
        case .bird: picked == week.count - 1 ? nil : (picked ?? -1) + 1
        case .nothing: nil
        }
    }
}

private struct Bird: View, Animatable {
    let week: [Day], picked: Int?
    var grow: CGFloat
    var animatableData: CGFloat { get { grow } set { grow = newValue } }

    enum Hit: Equatable { case feather(Int), bird, nothing }
    private static let base = CGPoint(x: 306, y: 246)
    private static func angle(_ i: Int) -> Double { 94 - Double(i) * 14.6 }
    private static func length(_ i: Int, _ week: [Day]) -> CGFloat {
        92 + 100 * CGFloat(week[i].words) / CGFloat(max(1, week.map(\.words).max() ?? 1))
    }
    static func hit(_ p: CGPoint, _ week: [Day]) -> Hit {
        let dx = base.x - p.x, dy = p.y - base.y, i = Int(((94 - atan2(dx, dy) * 180 / .pi) / 14.6).rounded()), far = hypot(dx, dy)
        // The wing covers the first stretch of the tail; the day's name counts as part of its feather.
        if week.indices.contains(i), far > 58, far < length(i, week) + 34 { return .feather(i) }
        return CGRect(x: 268, y: 10, width: 206, height: 282).contains(p) ? .bird : .nothing
    }

    var body: some View {
        let peak = week.max { $0.words < $1.words }!
        Canvas { ctx, _ in
            let base = Self.base, s: CGFloat = 1.2
            // Branch and leaves, behind everything.
            var branch = Path()
            branch.move(to: .init(x: 318, y: 290)); branch.addCurve(to: .init(x: 566, y: 262), control1: .init(x: 400, y: 288), control2: .init(x: 480, y: 262))
            ctx.stroke(branch, with: .color(Theme.mute), style: .init(lineWidth: 9, lineCap: .round))
            for (x, y, turn, l) in [(452.0, 270.0, -150.0, 40.0), (498, 266, -28, 46), (520, 264, 205, 34)] {
                ctx.drawLayer { c in
                    c.translateBy(x: x, y: y); c.rotate(by: .degrees(turn))
                    c.fill(Path(ParrotArt.feather(length: l, width: 20)), with: .color(Theme.ice))
                }
            }
            // Tail: oldest day on the left, today hanging straightest.
            for (i, d) in week.enumerated() {
                let angle = Self.angle(i), quiet = d.words == 0
                let l = Self.length(i, week) * grow, on = picked.map { $0 == i } ?? (d.id == peak.id && !quiet)
                ctx.drawLayer { c in
                    c.translateBy(x: base.x, y: base.y); c.rotate(by: .degrees(angle))
                    let f = Path(ParrotArt.feather(length: l, width: 25))
                    c.fill(f, with: .color(on ? Theme.accent : quiet ? Theme.line : Theme.mute))
                    c.stroke(f, with: .color(Theme.panel), lineWidth: 2.5)
                    var quill = Path(); quill.move(to: .init(x: 0, y: l * 0.3)); quill.addLine(to: .init(x: 0, y: l * 0.86))
                    c.stroke(quill, with: .color(.white.opacity(quiet ? 0.6 : 0.4)), lineWidth: 1.4)
                }
                let r = angle * .pi / 180, reach = l + 21
                let tip = CGPoint(x: base.x - sin(r) * reach, y: base.y + cos(r) * reach)
                let name = d.id.formatted(.dateTime.weekday(.abbreviated))
                ctx.opacity = picked == nil || on ? Double(grow) : 0     // a picked day stands alone
                ctx.draw(Text(name).font(Fonts.sans(12.5, on ? 600 : 400)).foregroundStyle(on ? Theme.ink : Theme.ink2), at: tip)
                ctx.opacity = 1
            }
            // Bird, feet and song.
            ctx.withCGContext { c in
                c.saveGState(); c.translateBy(x: 332, y: 42); c.scaleBy(x: s, y: s)
                ParrotArt.drawBody(c, ParrotArt.blue, open: 0.75)
                c.restoreGState()
            }
            for x in [350.0, 361, 380, 391] {
                ctx.fill(Path(roundedRect: .init(x: x, y: 264, width: 8, height: 26), cornerRadius: 4), with: .color(Color(cgColor: ParrotArt.blue.beak)))
            }
            if let picked {
                let n = week[picked].words
                ctx.draw(Text(n.formatted()).font(Fonts.sans(n < 1000 ? 36 : 25, 600)).foregroundStyle(Theme.accent), at: .init(x: 484, y: 92), anchor: .leading)
                ctx.draw(Text(n == 1 ? "word" : "words").font(Fonts.sans(13, 500)).foregroundStyle(Theme.ink2), at: .init(x: 485, y: 119), anchor: .leading)
                return
            }
            for (i, v) in [20.0, 46, 29].enumerated() {
                ctx.fill(Path(roundedRect: .init(x: 490 + CGFloat(i) * 17, y: 100 - v / 2, width: 8, height: v), cornerRadius: 4), with: .color(Theme.accent))
            }
        }
    }
}

// MARK: Heat map

/// Half a year of days, each a small feather. The bluer it is, the more you talked.
private struct HeatMap: View {
    let data: Insights
    private static let weeks = 26, left: CGFloat = 38, top: CGFloat = 24
    @State private var over: (day: Date, at: CGPoint)?
    @State private var width: CGFloat = 800
    private let cal = Calendar.current

    static func tint(_ level: Int) -> Color {
        [Theme.line, Color(.sRGB, red: 0.78, green: 0.86, blue: 0.98), Color(.sRGB, red: 0.56, green: 0.65, blue: 0.96),
         Color(.sRGB, red: 0.36, green: 0.41, blue: 0.93), Theme.accent][level]
    }
    static func shape(_ r: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: r.width * 0.5, bottomLeadingRadius: r.width * 0.16,
                               bottomTrailingRadius: r.width * 0.5, topTrailingRadius: r.width * 0.16).path(in: r)
    }

    private var step: CGFloat { (width - Self.left) / CGFloat(Self.weeks) }
    private var start: Date {
        let week = cal.dateInterval(of: .weekOfYear, for: Date())!.start
        return cal.date(byAdding: .weekOfYear, value: 1 - Self.weeks, to: week)!
    }
    private func day(_ c: Int, _ r: Int) -> Date { cal.date(byAdding: .day, value: c * 7 + r, to: start)! }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                title
                Spacer(minLength: 20)
                HStack(spacing: 5) {
                    Text("Quiet").sans(12.5, 400, Theme.ink2)
                    ForEach(0..<5, id: \.self) { l in Canvas { c, s in c.fill(Self.shape(.init(origin: .zero, size: s)), with: .color(Self.tint(l))) }.frame(width: 14, height: 14) }
                    Text("Chatty").sans(12.5, 400, Theme.ink2)
                }
                .accessibilityHidden(true)
            }
            Canvas { ctx, _ in
                let today = cal.startOfDay(for: Date()), side = step - 5
                for r in [1, 3, 5] {
                    ctx.draw(Text(day(0, r).formatted(.dateTime.weekday(.abbreviated))).font(Fonts.sans(12)).foregroundStyle(Theme.ink2),
                             at: .init(x: 0, y: Self.top + CGFloat(r) * step + side / 2), anchor: .leading)
                }
                for c in 0..<Self.weeks {
                    // Name a month at its first full week.
                    if cal.component(.day, from: day(c, 0)) <= 7 {
                        ctx.draw(Text(day(c, 0).formatted(.dateTime.month(.abbreviated))).font(Fonts.sans(12)).foregroundStyle(Theme.ink2),
                                 at: .init(x: Self.left + CGFloat(c) * step, y: 6), anchor: .leading)
                    }
                    for r in 0..<7 where day(c, r) <= today {
                        let rect = CGRect(x: Self.left + CGFloat(c) * step, y: Self.top + CGFloat(r) * step, width: side, height: side)
                        ctx.fill(Self.shape(rect), with: .color(Self.tint(data.warmth(day(c, r)))))
                        if over?.day == day(c, r) { ctx.stroke(Self.shape(rect.insetBy(dx: -1.5, dy: -1.5)), with: .color(Theme.ink), lineWidth: 1.5) }
                    }
                }
            }
            .frame(height: Self.top + step * 7)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onContinuousHover { phase in
                guard case .active(let p) = phase, p.x >= Self.left, p.y >= Self.top else { over = nil; return }
                let c = Int((p.x - Self.left) / step), r = Int((p.y - Self.top) / step)
                guard c < Self.weeks, r < 7, day(c, r) <= Date() else { over = nil; return }
                over = (day(c, r), .init(x: Self.left + (CGFloat(c) + 0.5) * step, y: Self.top + CGFloat(r) * step))
            }
            .overlay(alignment: .topLeading) {
                if let over {
                    let n = data.byDay[over.day] ?? 0
                    Text("\(over.day.formatted(.dateTime.day().month(.abbreviated))): \(n == 0 ? "quiet" : "\(n) word\(n == 1 ? "" : "s")")")
                        .font(Fonts.sans(12.5, 600)).foregroundStyle(.white).fixedSize()
                        .padding(.horizontal, 10).frame(height: 27).background(Theme.ink, in: .rect(cornerRadius: 10))
                        .position(x: min(max(over.at.x, 60), width - 60), y: over.at.y - 21).allowsHitTesting(false)
                }
            }
            .accessibilityElement().accessibilityLabel("Days you dictated in the last six months: \(data.byDay.count)")
        }
        .card()
    }

    @ViewBuilder private var title: some View {
        if let best = data.best {
            if data.streak > 1 { Finding(claim: "\(data.streak) days of singing in a row") }
            else { Finding(claim: "Your loudest day was \(best.day.formatted(.dateTime.day().month(.wide)))") }
        }
    }
}

// MARK: Hours

/// The day as a circle of 24 rays, midnight at the top.
private struct SingingHours: View {
    let data: Insights

    private var words: (claim: String, symbol: String) {
        switch data.hours {
        case .dawn: ("You sing at dawn, just like wild parrots", "sunrise.fill")
        case .morning: ("You sing in the morning, while wild parrots eat", "sun.max.fill")
        case .midday: ("You sing at midday, while wild parrots nap", "sun.max.fill")
        case .dusk: ("You sing at dusk, when parrots gather to roost", "sunset.fill")
        default: ("You’re a night parrot, a real bird that wakes after dark", "moon.fill")
        }
    }

    var body: some View {
        let peak = max(1, data.byHour.max() ?? 1), top = data.byHour.firstIndex(of: peak)
        VStack(alignment: .leading, spacing: 16) {
            Finding(claim: words.claim).frame(height: 44, alignment: .top)
            ZStack {
                Canvas { ctx, size in
                    let mid = CGPoint(x: size.width / 2, y: size.height / 2)
                    for h in 0..<24 {
                        let l = 7 + 52 * CGFloat(data.byHour[h]) / CGFloat(peak)
                        ctx.drawLayer { c in
                            c.translateBy(x: mid.x, y: mid.y); c.rotate(by: .degrees(Double(h) * 15))
                            c.fill(Path(roundedRect: .init(x: -3.5, y: -50 - l, width: 7, height: l), cornerRadius: 3.5),
                                   with: .color(h == top ? Theme.accent : data.byHour[h] == 0 ? Theme.line : Theme.mute))
                        }
                    }
                    for (h, name) in [(0, "midnight"), (6, "6 am"), (12, "noon"), (18, "6 pm")] {
                        let a = Double(h) * 15 * .pi / 180
                        ctx.draw(Text(name).font(Fonts.sans(12)).foregroundStyle(Theme.ink2),
                                 at: .init(x: mid.x + sin(a) * (h % 12 == 0 ? 0 : 128), y: mid.y - cos(a) * 122))
                    }
                }
                Circle().fill(Theme.ink).frame(width: 78, height: 78)
                Image(systemName: words.symbol).font(.system(size: 26)).foregroundStyle(Theme.ice)
            }
            .frame(height: 262).frame(maxWidth: .infinity)
            .accessibilityElement().accessibilityLabel("Most of your words come around \(top ?? 0):00")
        }
        .card()
    }
}

// MARK: Favourite word

/// The word you say most, echoed the way a parrot would.
private struct Favourite: View {
    let data: Insights
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let f = data.favourite {
                Finding(claim: "Your parrot has heard “\(f.word)” \(f.count) times").frame(height: 44, alignment: .top)
                ZStack(alignment: .bottomTrailing) {
                    VStack(alignment: .leading, spacing: -2) {
                        ForEach(0..<min(5, f.count), id: \.self) { i in
                            Text(f.word).font(Fonts.sans(52 - CGFloat(i) * 8, 600)).tracking(-1.2).lineLimit(1).minimumScaleFactor(0.5)
                                .foregroundStyle(i == 0 ? Theme.accent : Theme.ink.opacity(0.34 - Double(i) * 0.07))
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ParrotHead(open: 1).frame(width: 128, height: 116).scaleEffect(x: -1)
                }
                .frame(height: 262).accessibilityHidden(true)
            } else {
                Finding(claim: "Repeat a word and your parrot picks it up").frame(height: 44, alignment: .top)
                ParrotHead().frame(width: 150, height: 136).frame(maxWidth: .infinity).frame(height: 262)
            }
        }
        .card()
    }
}
