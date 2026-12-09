// make-icon.swift — draw the MacStorage app icon as a 1024-pixel PNG.
//
//   swift scripts/make-icon.swift <out.png>
//
// The icon is drawn rather than committed as a binary so it is reviewable and
// rebuilt with the app. scripts/build-app.sh turns the PNG into AppIcon.icns.
import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write("usage: make-icon.swift <out.png>\n".data(using: .utf8)!)
    exit(2)
}

let side = 1024
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
), let context = NSGraphicsContext(bitmapImageRep: rep) else {
    FileHandle.standardError.write("make-icon: could not create a bitmap\n".data(using: .utf8)!)
    exit(1)
}

NSGraphicsContext.current = context

// Apple's icon grid: an 824-point rounded square centred on a 1024 canvas.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.shadowBlurRadius = 24
shadow.set()
NSColor.black.setFill()
shape.fill()
NSGraphicsContext.restoreGraphicsState()

NSGradient(
    starting: NSColor(calibratedRed: 0.20, green: 0.55, blue: 0.98, alpha: 1),
    ending: NSColor(calibratedRed: 0.05, green: 0.27, blue: 0.62, alpha: 1)
)?.draw(in: shape, angle: -90)

// The drive glyph, in white, with a little room below for the usage bar.
let config = NSImage.SymbolConfiguration(pointSize: 420, weight: .regular)
    .applying(.init(paletteColors: [.white]))
if let glyph = NSImage(systemSymbolName: "internaldrive", accessibilityDescription: nil)?
    .withSymbolConfiguration(config) {
    let size = glyph.size
    glyph.draw(in: NSRect(x: (CGFloat(side) - size.width) / 2, y: 430,
                          width: size.width, height: size.height))
}

// A usage bar: mostly freed space, a small used part.
let track = NSRect(x: 252, y: 250, width: 520, height: 64)
NSColor.white.withAlphaComponent(0.28).setFill()
NSBezierPath(roundedRect: track, xRadius: 32, yRadius: 32).fill()
NSColor.white.setFill()
NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: 190, height: track.height),
             xRadius: 32, yRadius: 32).fill()

NSGraphicsContext.current = nil

guard let png = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write("make-icon: could not encode the PNG\n".data(using: .utf8)!)
    exit(1)
}
do {
    try png.write(to: URL(fileURLWithPath: arguments[1]))
} catch {
    FileHandle.standardError.write("make-icon: \(error.localizedDescription)\n".data(using: .utf8)!)
    exit(1)
}
