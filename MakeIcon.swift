import AppKit

/// Genera AppIcon.iconset para el icono de Finder. El icono de la barra de menú se dibuja en la app.
let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

_ = NSApplication.shared

try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

for (name, px) in specs {
    let data = png(pixels: px)
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    try data.write(to: url)
}

func png(pixels: Int) -> Data {
    let size = NSSize(width: pixels, height: pixels)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fatalError("No se pudo crear el bitmap")
    }
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    drawIcon(in: NSRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("No se pudo codificar el PNG")
    }
    return data
}

func drawIcon(in rect: NSRect) {
    let bg = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.22, yRadius: rect.height * 0.22)
    NSColor(srgbRed: 0.16, green: 0.42, blue: 0.82, alpha: 1).setFill()
    bg.fill()

    let point = rect.width * 0.52
    let config = NSImage.SymbolConfiguration(pointSize: point, weight: .medium)
    let symbol = NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: nil)
        ?? NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: nil)
    guard let symbol, let sized = symbol.withSymbolConfiguration(config) else { return }
    let tinted = tint(sized, NSColor.white)
    let frame = NSRect(
        x: rect.midX - tinted.size.width / 2,
        y: rect.midY - tinted.size.height / 2,
        width: tinted.size.width,
        height: tinted.size.height
    )
    tinted.draw(in: frame, from: NSRect(origin: .zero, size: tinted.size), operation: .sourceOver, fraction: 1)
}

func tint(_ image: NSImage, _ color: NSColor) -> NSImage {
    let copy = NSImage(size: image.size)
    copy.lockFocus()
    image.draw(in: NSRect(origin: .zero, size: image.size))
    color.set()
    NSRect(origin: .zero, size: image.size).fill(using: .sourceAtop)
    copy.unlockFocus()
    return copy
}
