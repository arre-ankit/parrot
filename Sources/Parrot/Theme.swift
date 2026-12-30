import AppKit
import SwiftUI

/// The Story tokens: pale lavender, white panels, near-black ink, one electric blue.
enum Theme {
    private static func hex(_ h: UInt32) -> Color {
        Color(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255)
    }
    static let ground = hex(0xEEEDFA)
    static let side = hex(0xE1DFF3)      // the window behind the page
    static let panel = Color.white
    static let soft = hex(0xF6F5FD)
    static let line = hex(0xEAE8F5)
    static let edge = hex(0xD9D7EE)
    static let track = hex(0xDFDDF2)
    static let ink = hex(0x0D0C1A)
    static let ink2 = hex(0x625F78)
    static let accent = hex(0x2A2EE8)
    static let selected = hex(0xECEEFF)
    static let ice = hex(0xB9DCF8)
    static let mute = hex(0xCFCCE6)      // marks that are not the point
    static let bad = hex(0xC22A1C)
    static let badSoft = hex(0xFBE6E3)

    static let ease = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.42)
    static let fast = Animation.easeOut(duration: 0.16)
}

/// Loads the two bundled variable fonts and hands out weights and widths of them.
enum Fonts {
    private static func descriptor(_ file: String) -> CTFontDescriptor? {
        guard let url = Bundle.main.url(forResource: file, withExtension: "ttf", subdirectory: "Fonts") else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first
    }
    private static let sansBase = descriptor("InstrumentSans"), serifBase = descriptor("RobotoSerif")

    private static func make(_ base: CTFontDescriptor?, _ size: CGFloat, _ axes: [Int: CGFloat]) -> Font? {
        guard let base else { return nil }
        let d = CTFontDescriptorCreateCopyWithAttributes(base, [kCTFontVariationAttribute: axes] as CFDictionary)
        return Font(CTFontCreateWithFontDescriptor(d, size, nil))
    }
    private static let wght = 0x77676874, wdth = 0x77647468, opsz = 0x6F70737A

    static func sans(_ size: CGFloat, _ weight: CGFloat = 400) -> Font {
        make(sansBase, size, [wght: weight]) ?? .system(size: size, weight: weight >= 600 ? .semibold : .regular)
    }
    /// Condensed, light, large: for the single figure on a screen.
    static func figure(_ size: CGFloat) -> Font {
        make(serifBase, size, [wght: 300, wdth: 50, opsz: 144]) ?? .system(size: size, weight: .light, design: .serif)
    }
}

extension View {
    func sans(_ size: CGFloat, _ weight: CGFloat = 400, _ color: Color = Theme.ink) -> some View {
        font(Fonts.sans(size, weight)).foregroundStyle(color)
    }
}

/// Black pill, white pill, or quiet text, as in Story.
struct Pill: ButtonStyle {
    enum Kind { case primary, second, quiet, danger }
    var kind = Kind.primary
    var height: CGFloat = 36

    func makeBody(configuration c: Configuration) -> some View { Face(c: c, kind: kind, height: height) }

    private struct Face: View {
        let c: Configuration; let kind: Kind; let height: CGFloat
        @State private var over = false
        @Environment(\.isEnabled) private var on

        var body: some View {
            let (fg, bg): (Color, Color) = switch kind {
            case .primary: (.white, over ? Theme.accent : Theme.ink)
            case .second: (Theme.ink, Theme.panel)
            case .quiet: (over ? Theme.accent : Theme.ink, .clear)
            case .danger: over ? (.white, Theme.bad) : (Theme.bad, Theme.badSoft)
            }
            c.label.font(Fonts.sans(13.5, 600)).lineLimit(1)
                .foregroundStyle(on ? fg : Theme.ink2)
                .padding(.horizontal, kind == .quiet ? 8 : 16).frame(height: height)
                .background(on ? bg : Theme.soft, in: .capsule)
                .overlay { if kind == .second { Capsule().strokeBorder(over ? Theme.ink : Theme.edge, lineWidth: 1) } }
                .contentShape(.capsule)
                .scaleEffect(c.isPressed ? 0.97 : 1)
                .animation(Theme.fast, value: over).animation(Theme.fast, value: c.isPressed)
                .onHover { over = $0 }
        }
    }
}

struct IconButton: View {
    let symbol: String, label: String
    var size: CGFloat = 30
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.43, weight: .medium))
                .foregroundStyle(over ? Theme.ink : Theme.ink2)
                .frame(width: size, height: size)
                .background(over ? Theme.soft : .clear, in: .circle).contentShape(.circle)
        }
        .buttonStyle(.plain).onHover { over = $0 }.help(label).accessibilityLabel(label)
    }
}

/// A white pill that slides in a tinted track.
struct Segmented<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var value: T
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { o in
                Button { value = o.0 } label: {
                    Text(o.1).sans(13, 600, value == o.0 ? Theme.ink : Theme.ink2)
                        .padding(.horizontal, 14).frame(height: 30)
                        .background { if value == o.0 { Capsule().fill(Theme.panel).matchedGeometryEffect(id: "on", in: ns) } }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain).accessibilityAddTraits(value == o.0 ? .isSelected : [])
            }
        }
        .padding(3).background(Theme.track, in: .capsule).animation(Theme.ease, value: value)
    }
}

/// Fixed bars: the shape of one recording. The same mark runs through the pill, the week chart, each recording and the icon.
struct Bars: View {
    let values: [Float]
    var progress: Double = 1
    var on: Color, off: Color
    var body: some View {
        Canvas { ctx, size in
            let step = size.width / CGFloat(max(1, values.count)), w = min(3, step * 0.6)
            for (i, v) in values.enumerated() {
                let h = max(w, CGFloat(v) * size.height)
                let r = CGRect(x: CGFloat(i) * step + (step - w) / 2, y: (size.height - h) / 2, width: w, height: h)
                let lit = Double(i) < progress * Double(values.count)
                ctx.fill(Path(roundedRect: r, cornerRadius: w / 2), with: .color(lit ? on : off))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The app's mark: five bars.
struct Mark: View {
    var color: Color = .white
    var body: some View { Bars(values: [0.35, 0.75, 1, 0.55, 0.3], on: color, off: color) }
}

/// A tick drawn in one stroke.
struct Tick: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: .init(x: r.minX + r.width * 0.16, y: r.minY + r.height * 0.54))
        p.addLine(to: .init(x: r.minX + r.width * 0.40, y: r.minY + r.height * 0.80))
        p.addLine(to: .init(x: r.minX + r.width * 0.86, y: r.minY + r.height * 0.22))
        return p
    }
}
