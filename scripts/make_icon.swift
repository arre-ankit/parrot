// Draws the app icon: a parrot singing the app's sound bars. Built together with Sources/Parrot/ParrotArt.swift.
import AppKit
@main struct Icon {
    static func render(_ px: Int) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let c = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
        c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        c.translateBy(x: 0, y: 1024); c.scaleBy(x: 1, y: -1)
        c.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil))
        c.clip()
        c.setFillColor(ParrotArt.rgb(0x2A2EE8)); c.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        c.saveGState()
        c.translateBy(x: 232, y: 336); c.scaleBy(x: 4, y: 4); c.rotate(by: -8 * .pi / 180)
        ParrotArt.drawBust(c, ParrotArt.white, open: 1)
        c.restoreGState()
        c.setFillColor(ParrotArt.rgb(0xB9DCF8))
        for (i, h) in [70.0, 170, 110].enumerated() {
            c.addPath(CGPath(roundedRect: CGRect(x: 752 + Double(i) * 50, y: 372 - h / 2, width: 28, height: h), cornerWidth: 14, cornerHeight: 14, transform: nil))
        }
        c.fillPath()
        return rep
    }
    static func main() throws {
        let out = CommandLine.arguments[1]
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        for pt in [16, 32, 128, 256, 512] { for scale in [1, 2] {
            try render(pt * scale).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: "\(out)/icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
        } }
    }
}
