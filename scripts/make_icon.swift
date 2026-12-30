// Draws the app icon: the blue parrot on a white tile. Built together with Sources/Parrot/ParrotArt.swift.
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
        c.setFillColor(ParrotArt.rgb(0xFFFFFF)); c.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        c.saveGState()
        c.translateBy(x: 512 - 62 * 5.7, y: 512 - 30 * 5.7); c.scaleBy(x: 5.7, y: 5.7)
        ParrotArt.drawHead(c, ParrotArt.blue, open: 0.9)
        c.restoreGState()
        // A thin edge, so the white tile still shows on a white window.
        c.addPath(CGPath(roundedRect: CGRect(x: 102, y: 102, width: 820, height: 820), cornerWidth: 184, cornerHeight: 184, transform: nil))
        c.setStrokeColor(ParrotArt.rgb(0xD9D7EE)); c.setLineWidth(5); c.strokePath()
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
