// Puts pictures side by side, two to a row. Usage: swift sheet.swift out.png a.png b.png ...
import AppKit
let a = CommandLine.arguments, w = 900, h = 630, f = a.dropFirst(2), rows = (f.count + 1) / 2
let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * 2 + 10, pixelsHigh: (h + 10) * rows, bitsPerSample: 8, samplesPerPixel: 4,
                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
for (i, p) in f.enumerated() { NSImage(contentsOfFile: p)?.draw(in: NSRect(x: (i % 2) * (w + 10), y: (rows - 1 - i / 2) * (h + 10), width: w, height: h)) }
try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[1]))
