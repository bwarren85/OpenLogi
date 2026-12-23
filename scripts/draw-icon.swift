// Draws MXBar's app icon, a white mouse on amber, at every macOS size into an AppIcon.appiconset.
// Usage: swift scripts/draw-icon.swift app/MXBar/Assets.xcassets/AppIcon.appiconset
import AppKit
import CoreGraphics

let out = URL(fileURLWithPath: CommandLine.arguments[1])
/// The plate's deepest amber, and the wheel's.
let deep: UInt32 = 0xe07a1f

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
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: color(0x000000, 0.30))
    ctx.addPath(platePath)
    ctx.setFillColor(color(deep))
    ctx.fillPath()
    ctx.restoreGState()

    // The key light's warm colour, deeper at the bottom left.
    ctx.saveGState()
    ctx.addPath(platePath)
    ctx.clip()
    let amber = CGGradient(colorsSpace: space, colors: [color(deep), color(0xf2a64a)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(amber, start: CGPoint(x: plate.minX, y: plate.maxY),
                           end: CGPoint(x: plate.maxX, y: plate.minY), options: [])
    ctx.restoreGState()

    // The mouse: a white pill, flat, with its wheel as a dot in the plate's colour.
    let pill = CGRect(x: 382, y: 282, width: 260, height: 460)
    ctx.addPath(CGPath(roundedRect: pill, cornerWidth: 130, cornerHeight: 130, transform: nil))
    ctx.setFillColor(color(0xffffff))
    ctx.fillPath()
    ctx.addEllipse(in: CGRect(x: 512 - 40, y: 420 - 40, width: 80, height: 80))
    ctx.setFillColor(color(deep))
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
