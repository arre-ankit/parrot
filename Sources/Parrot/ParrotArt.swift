import CoreGraphics
import Foundation

/// The parrot, drawn once and used by the icon, the menu bar, the sidebar and Insights.
/// Shapes are written like SVG paths in a space where the head is about 100 units wide, y down, facing right.
enum ParrotArt {
    struct Palette {
        var body, wing, cheek, beak, beakLow, mouth, eye: CGColor
    }
    static func rgb(_ h: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
    }
    static let blue = Palette(body: rgb(0x2A2EE8), wing: rgb(0x1B1EB4), cheek: rgb(0xFFFFFF), beak: rgb(0xE8590C), beakLow: rgb(0xC24505), mouth: rgb(0x0D0C1A), eye: rgb(0x0D0C1A))
    static let white = Palette(body: rgb(0xFFFFFF), wing: rgb(0xB9DCF8), cheek: rgb(0xD9ECFB), beak: rgb(0xFF7A2E), beakLow: rgb(0xE8590C), mouth: rgb(0x0D0C1A), eye: rgb(0x0D0C1A))

    /// Absolute M, L, C, Q and Z.
    static func path(_ d: String) -> CGPath {
        let p = CGMutablePath()
        var t = d.replacingOccurrences(of: ",", with: " ").split(separator: " ")[...]
        func pt() -> CGPoint { CGPoint(x: Double(t.removeFirst())!, y: Double(t.removeFirst())!) }
        while let c = t.popFirst() {
            switch c {
            case "M": p.move(to: pt())
            case "L": p.addLine(to: pt())
            case "C": let a = pt(), b = pt(); p.addCurve(to: pt(), control1: a, control2: b)
            case "Q": let a = pt(); p.addQuadCurve(to: pt(), control: a)
            default: p.closeSubpath()
            }
        }
        return p
    }

    static let crest = [path("M 40 20 C 30 8 18 2 6 4 C 10 16 20 26 36 30 Z"),
                        path("M 46 17 C 40 4 30 -8 16 -12 C 16 2 24 16 40 26 Z"),
                        path("M 54 16 C 54 2 48 -12 36 -20 C 32 -6 36 10 46 22 Z")]
    static let head = path("M 14 62 C 10 34 28 14 50 14 C 70 14 82 28 82 46 C 82 64 70 78 52 80 C 34 82 18 78 14 62 Z")
    static let cheek = path("M 56 28 C 70 26 80 36 80 48 C 80 62 70 70 60 68 C 50 66 46 58 46 48 C 46 38 48 30 56 28 Z")
    static let beakTop = path("M 72 25 C 94 18 116 32 116 62 C 116 66 112 67 110 63 C 105 53 94 49 79 50 C 74 44 71 34 72 25 Z")
    static let beakBottom = path("M 76 54 C 86 54 97 59 100 67 C 97 77 82 78 73 68 C 72 62 73 57 76 54 Z")
    static let mouth = path("M 72 42 C 84 44 93 49 95 55 C 95 63 90 69 84 72 C 78 72 74 70 71 66 Z")
    static let tongue = path("M 76 62 C 80 56 88 56 92 61 C 90 67 86 70 82 71 C 78 70 76 67 76 62 Z")

    private static func fill(_ c: CGContext, _ p: CGPath, _ color: CGColor) { c.addPath(p); c.setFillColor(color); c.fillPath() }
    private static func turn(_ c: CGContext, _ deg: CGFloat, about p: CGPoint, _ draw: () -> Void) {
        c.saveGState(); c.translateBy(x: p.x, y: p.y); c.rotate(by: deg * .pi / 180); c.translateBy(x: -p.x, y: -p.y); draw(); c.restoreGState()
    }

    /// `open` runs from 0, beak shut, to 1, full song.
    static func drawHead(_ c: CGContext, _ k: Palette, open: CGFloat) {
        for (i, f) in crest.enumerated() { fill(c, f, i == 1 ? k.wing : k.body) }
        let hinge = CGPoint(x: 76, y: 50)
        if open > 0.05 { fill(c, mouth, k.mouth); fill(c, tongue, rgb(0xF4A6A0)) }
        turn(c, -14 + 38 * open, about: hinge) { fill(c, beakBottom, k.beakLow) }
        fill(c, head, k.body)
        fill(c, cheek, k.cheek)
        turn(c, -15 * open, about: hinge) { fill(c, beakTop, k.beak) }
        c.setFillColor(k.eye); c.fillEllipse(in: CGRect(x: 56, y: 36, width: 12, height: 12))
        c.setFillColor(rgb(0xFFFFFF)); c.fillEllipse(in: CGRect(x: 62, y: 38, width: 4, height: 4))
    }

    static let torso = path("M 16 52 C 0 84 -22 118 -30 158 C -34 184 -14 198 12 192 C 50 184 78 146 80 104 C 81 84 82 66 80 50 Z")
    static let belly = path("M 78 70 C 84 110 62 158 18 186 C 44 178 78 146 80 104 Z")
    static let wings = [path("M 14 82 C -8 104 -40 152 -52 206 C -18 196 26 164 40 126 C 46 104 36 82 14 82 Z"),
                        path("M 16 84 C -2 100 -24 134 -32 172 C -4 164 26 142 36 116 C 40 98 32 84 16 84 Z")]

    /// The whole bird. Its tail is drawn separately, because in Insights the tail is the chart.
    static func drawBody(_ c: CGContext, _ k: Palette, open: CGFloat) {
        fill(c, torso, k.body)
        fill(c, wings[0], k.wing)
        fill(c, wings[1], k.body)
        drawHead(c, k, open: open)
    }

    /// One tail feather pointing down from the origin.
    static func feather(length l: CGFloat, width w: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addCurve(to: CGPoint(x: 0, y: l), control1: CGPoint(x: w * 0.72, y: l * 0.28), control2: CGPoint(x: w * 0.8, y: l * 0.94))
        p.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: -w * 0.8, y: l * 0.94), control2: CGPoint(x: -w * 0.72, y: l * 0.28))
        return p
    }

    /// Bust used in the icon: head and chest running off the bottom edge.
    static let bust = path("M 14 56 C 4 90 -12 120 -16 230 L 96 230 C 98 140 84 104 80 50 Z")
    static func drawBust(_ c: CGContext, _ k: Palette, open: CGFloat) {
        fill(c, bust, k.body)
        fill(c, path("M 8 92 C -10 114 -18 140 -22 230 L 26 230 C 40 170 42 126 36 110 C 30 94 20 88 8 92 Z"), k.wing)
        drawHead(c, k, open: open)
    }

    /// The head with a white edge around it, so it reads on a light or a dark menu bar.
    static func drawEdged(_ c: CGContext, _ k: Palette, open: CGFloat, edge: CGFloat) {
        func turned(_ p: CGPath, _ deg: CGFloat) -> CGPath {
            var t = CGAffineTransform(translationX: 76, y: 50).rotated(by: deg * .pi / 180).translatedBy(x: -76, y: -50)
            return p.copy(using: &t)!
        }
        c.setStrokeColor(rgb(0xFFFFFF)); c.setLineWidth(edge * 2); c.setLineJoin(.round)
        for p in crest + [head, turned(beakTop, -15 * open), turned(beakBottom, -14 + 38 * open)] { c.addPath(p); c.strokePath() }
        drawHead(c, k, open: open)
    }
}
