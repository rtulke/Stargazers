// Draws the app icon and writes an .icns file.
// Usage: swift scripts/make-icon.swift Resources/AppIcon.icns
import AppKit

func starPath(center: CGPoint, radius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    for index in 0..<10 {
        let distance = index.isMultiple(of: 2) ? radius : radius * 0.46
        let angle = CGFloat.pi / 2 + CGFloat(index) * .pi / 5
        let point = CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
        index == 0 ? path.move(to: point) : path.addLine(to: point)
    }
    path.closeSubpath()
    return path
}

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func gradient(_ top: UInt32, _ bottom: UInt32) -> CGGradient {
    CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(top), color(bottom)] as CFArray,
        locations: [0, 1])!
}

func render(pixels: Int) -> Data {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)

    // Apple's icon grid: an 824 pt tile centered on a 1024 pt canvas.
    let tile = CGPath(
        roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
        cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 22 * scale, color: color(0, 0.35))
    context.addPath(tile)
    context.setFillColor(color(0x1B1F3B))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tile)
    context.clip()
    context.drawLinearGradient(
        gradient(0x4B4FD9, 0x14172E), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    for (index, height) in [130, 200, 290, 400, 530].enumerated() {
        let bar = CGRect(x: 212 + index * 124, y: 210, width: 104, height: height)
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 26, cornerHeight: 26, transform: nil))
        context.setFillColor(color(0xFFFFFF, 0.14 + 0.05 * CGFloat(index)))
        context.fillPath()
    }
    context.restoreGState()

    let star = starPath(center: CGPoint(x: 512, y: 520), radius: 270)
    context.setLineJoin(.round)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 40 * scale, color: color(0, 0.45))
    context.addPath(star)
    context.setLineWidth(56)
    context.setStrokeColor(color(0xFFB020))
    context.setFillColor(color(0xFFB020))
    context.drawPath(using: .fillStroke)
    context.restoreGState()
    // Fill and outline are painted separately; the outline rounds the corners.
    for shape in [star, star.copy(strokingWithWidth: 56, lineCap: .round, lineJoin: .round, miterLimit: 10)] {
        context.saveGState()
        context.addPath(shape)
        context.clip()
        context.drawLinearGradient(
            gradient(0xFFE27A, 0xFF9F0A), start: CGPoint(x: 512, y: 820), end: CGPoint(x: 512, y: 270), options: [])
        context.restoreGState()
    }

    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

let output = URL(filePath: CommandLine.arguments.dropFirst().first ?? "Resources/AppIcon.icns")
let iconset = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }
for size in [16, 32, 128, 256, 512] {
    try render(pixels: size).write(to: iconset.appending(path: "icon_\(size)x\(size).png"))
    try render(pixels: size * 2).write(to: iconset.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", output.path])
iconutil.waitUntilExit()
precondition(iconutil.terminationStatus == 0, "iconutil failed")
