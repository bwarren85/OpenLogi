import AppKit

/// What the menu bar icon says: MXBar's "Pair" mark (the mouse and the
/// camera), with what's going on drawn inside it.
struct MenuBarMark: Equatable, Sendable {
    /// The camera is streaming, to any app: a red centre in the ring.
    var isCameraLive = false
    /// The ring is filled in.
    var isLightOn = false
    /// A connected mouse is nearly empty: the mouse drains to a red sliver.
    var isMouseLow = false

    /// Red is the only colour in it. Without any, macOS can tint the mark
    /// itself, as it does every other plain icon.
    var hasColour: Bool { isCameraLive || isMouseLow }

    /// For VoiceOver.
    var label: String {
        ["Emmex",
         isCameraLive ? "camera live" : nil,
         isLightOn ? "key light on" : nil,
         isMouseLow ? "mouse battery low" : nil]
            .compactMap(\.self).joined(separator: ", ")
    }

    /// One shape of the mark, on its grid.
    struct Part: Equatable {
        enum Ink { case mark, red }
        enum Style: Equatable {
            case fill
            case stroke(width: CGFloat)
        }

        let ink: Ink
        let style: Style
        let rect: CGRect
        /// Half the width, so the ends are round: a capsule or a circle.
        var radius: CGFloat { rect.width / 2 }
    }

    /// The square grid the parts are on.
    static let grid: CGFloat = 36

    var parts: [Part] {
        var parts: [Part] = []
        if isMouseLow {
            parts.append(Part(ink: .mark, style: .stroke(width: 2.5),
                              rect: CGRect(x: 6.25, y: 8.25, width: 8.5, height: 19.5)))
            parts.append(Part(ink: .red, style: .fill, rect: CGRect(x: 8.6, y: 20.6, width: 3.8, height: 5.2)))
        } else {
            parts.append(Part(ink: .mark, style: .fill, rect: CGRect(x: 5, y: 7, width: 11, height: 22)))
        }
        parts.append(isLightOn
            ? Part(ink: .mark, style: .fill, rect: Self.ring(8))
            : Part(ink: .mark, style: .stroke(width: 3), rect: Self.ring(6.5)))
        if isCameraLive {
            // Larger on the filled ring, where nothing sets it off.
            parts.append(Part(ink: .red, style: .fill, rect: Self.ring(isLightOn ? 3.9 : 3)))
        }
        return parts
    }

    /// A circle around the ring's middle.
    private static func ring(_ radius: CGFloat) -> CGRect {
        CGRect(x: 26 - radius, y: 18 - radius, width: radius * 2, height: radius * 2)
    }
}

/// Draws the mark for the menu bar. A bare image in the button, with nothing
/// attached, is what menu bar managers can move and hide, and one size in
/// every state keeps the icons beside it still.
enum MenuBarIcon {
    static let size = NSSize(width: 18, height: 18)

    /// With no red in it, a template image, which macOS colours for the menu
    /// bar and a press. With red, it's drawn for a dark or a light menu bar.
    static func image(_ mark: MenuBarMark, onDark isDark: Bool) -> NSImage {
        let parts = mark.parts
        // Solid in a template: macOS adds its own transparency.
        let ink: NSColor = isDark ? .white : mark.hasColour ? .black.withAlphaComponent(0.85) : .black
        let image = NSImage(size: size, flipped: true) { bounds in
            let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            appearance?.performAsCurrentDrawingAppearance { draw(parts, ink: ink, in: bounds) }
            return true
        }
        image.isTemplate = !mark.hasColour
        image.accessibilityDescription = mark.label
        return image
    }

    /// Whether a menu bar with this appearance is dark. It follows the
    /// wallpaper, so it can differ from the rest of the Mac.
    static func isDark(_ appearance: NSAppearance) -> Bool {
        let dark: [NSAppearance.Name] = [.darkAqua, .vibrantDark]
        return appearance.bestMatch(from: [.aqua, .vibrantLight] + dark).map(dark.contains) ?? false
    }

    private static func draw(_ parts: [MenuBarMark.Part], ink: NSColor, in bounds: NSRect) {
        let unit = bounds.width / MenuBarMark.grid
        for part in parts {
            let rect = CGRect(x: part.rect.minX * unit, y: part.rect.minY * unit,
                              width: part.rect.width * unit, height: part.rect.height * unit)
            let path = NSBezierPath(roundedRect: rect, xRadius: part.radius * unit, yRadius: part.radius * unit)
            switch part.ink {
            case .mark: ink.set()
            case .red: NSColor.systemRed.set()
            }
            switch part.style {
            case .fill: path.fill()
            case .stroke(let width):
                path.lineWidth = width * unit
                path.stroke()
            }
        }
    }
}
