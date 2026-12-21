// Draws MXBar's "Pair" app icon at every macOS size into an AppIcon.appiconset.
// Usage: swift scripts/draw-icon.swift app/MXBar/Assets.xcassets/AppIcon.appiconset
import AppKit
import CoreGraphics

let out = URL(fileURLWithPath: CommandLine.arguments[1])

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

func draw(pixels: Int) -> Data {
    let s = CGFloat(pixels)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Work in a 1024 canvas, y down, like the design grid.
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: s / 1024, y: -s / 1024)

    // macOS icon grid: an 824 rounded square centred in 1024.
    let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
    let platePath = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: color(0x000000, 0.35))
    ctx.addPath(platePath)
    ctx.setFillColor(color(0x16171a))
    ctx.fillPath()
    ctx.restoreGState()

    // Graphite gradient, lighter at the top.
    ctx.saveGState()
    ctx.addPath(platePath)
    ctx.clip()
    let graphite = CGGradient(colorsSpace: space, colors: [color(0x3a3d44), color(0x16171a)] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(graphite, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
    // A hairline highlight along the top edge.
    ctx.addPath(CGPath(roundedRect: plate.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
    ctx.setStrokeColor(color(0xffffff, 0.10))
    ctx.setLineWidth(4)
    ctx.strokePath()
    ctx.restoreGState()

    // The design's 100-unit mockup, mapped onto the plate.
    func p(_ v: CGFloat) -> CGFloat { 100 + v * 8.24 }
    func len(_ v: CGFloat) -> CGFloat { v * 8.24 }

    // The pill (the mouse).
    let pill = CGRect(x: p(22), y: p(26), width: len(24), height: len(48))
    ctx.addPath(CGPath(roundedRect: pill, cornerWidth: len(12), cornerHeight: len(12), transform: nil))
    ctx.setFillColor(color(0xffffff))
    ctx.fillPath()

    // The lens (the camera): accent blue, darker at the bottom, with a pupil.
    let lens = CGRect(x: p(66 - 14), y: p(50 - 14), width: len(28), height: len(28))
    ctx.saveGState()
    ctx.addEllipse(in: lens)
    ctx.clip()
    let blue = CGGradient(colorsSpace: space, colors: [color(0x4aa3ff), color(0x0a6cff)] as CFArray,
                          locations: [0, 1])!
    ctx.drawLinearGradient(blue, start: CGPoint(x: 0, y: lens.minY), end: CGPoint(x: 0, y: lens.maxY), options: [])
    ctx.restoreGState()
    let pupil = CGRect(x: p(66 - 5), y: p(50 - 5), width: len(10), height: len(10))
    ctx.addEllipse(in: pupil)
    ctx.setFillColor(color(0x16171a, 0.55))
    ctx.fillPath()

    let image = ctx.makeImage()!
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try! draw(pixels: points * scale).write(to: out.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try! json.write(to: out.appendingPathComponent("Contents.json"))
print("wrote \(images.count) sizes")
