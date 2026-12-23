import AppKit

/// What the menu bar icon says: the app icon turned inside out. A solid
/// rounded square with the mouse cut out of it and the wheel left as a dot,
/// with what's going on drawn in the cut-out.
struct MenuBarMark: Equatable, Sendable {
    /// The camera is streaming, to any app: the dot is red.
    var isCameraLive = false
    /// The dot is larger.
    var isLightOn = false
    /// A connected mouse is nearly empty: a red sliver at the mouse's bottom.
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
        /// `cut` takes away what's under it, leaving the menu bar showing.
        enum Ink { case mark, red, cut }

        let ink: Ink
        let rect: CGRect
        /// The corners' radius: half the width, for a capsule or a circle,
        /// unless given.
        var corner: CGFloat?
        var radius: CGFloat { corner ?? rect.width / 2 }
    }

    /// The square grid the parts are on.
    static let grid: CGFloat = 36
    /// The square, the same in every state.
    static let plate = CGRect(x: 3, y: 3, width: 30, height: 30)
    private static let mouse = CGRect(x: 12, y: 8, width: 12, height: 20)

    var parts: [Part] {
        var parts = [
            Part(ink: .mark, rect: Self.plate, corner: 7.5),
            Part(ink: .cut, rect: Self.mouse),
        ]
        if isMouseLow {
            parts.append(Part(ink: .red, rect: CGRect(x: 14, y: 21.5, width: 8, height: 4.5), corner: 2.25))
        }
        let radius: CGFloat = isLightOn ? 3.8 : 2.8
        parts.append(Part(ink: isCameraLive ? .red : .mark,
                          rect: CGRect(x: 18 - radius, y: 14.5 - radius, width: radius * 2, height: radius * 2)))
        return parts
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
            let context = NSGraphicsContext.current
            switch part.ink {
            case .mark: ink.set()
            case .red: NSColor.systemRed.set()
            case .cut:
                NSColor.black.set()
                context?.compositingOperation = .destinationOut
            }
            path.fill()
            context?.compositingOperation = .sourceOver
        }
    }
}
