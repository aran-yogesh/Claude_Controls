import AppKit

/// Draws the ClaudeNotifier app icon (orange rounded square with a white
/// starburst) and writes it as a 1024px PNG to the given path.
let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()

// Rounded-square background in Claude terracotta
let bg = NSBezierPath(
    roundedRect: NSRect(x: 80, y: 80, width: size - 160, height: size - 160),
    xRadius: 185, yRadius: 185)
NSColor(calibratedRed: 0.85, green: 0.47, blue: 0.34, alpha: 1).setFill()
bg.fill()

// White 8-ray starburst
let center = NSPoint(x: size / 2, y: size / 2)
let ray = NSBezierPath()
ray.lineWidth = 78
ray.lineCapStyle = .round
NSColor.white.setStroke()
for i in 0..<8 {
    let angle = CGFloat(i) * .pi / 4
    ray.move(to: NSPoint(x: center.x + cos(angle) * 70, y: center.y + sin(angle) * 70))
    ray.line(to: NSPoint(x: center.x + cos(angle) * 285, y: center.y + sin(angle) * 285))
}
ray.stroke()

img.unlockFocus()

guard let tiff = img.tiffRepresentation,
    let rep = NSBitmapImageRep(data: tiff),
    let png = rep.representation(using: .png, properties: [:])
else {
    fatalError("could not render icon")
}
try! png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
