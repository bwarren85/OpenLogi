import Foundation

/// The room's light sensor as set up in Settings. It's read by running a
/// shortcut the user made, which returns the lux.
struct RoomSensor: Equatable, Codable, Sendable {
    /// Off keeps the shortcut's name but never runs it.
    var isOn = false
    var shortcut = ""
    var curve = LuxCurve()

    /// The shortcut to run; `nil` when the sensor isn't to be used.
    var shortcutToRun: String? { isOn && !shortcut.isEmpty ? shortcut : nil }
}

/// The key light's brightness for the light in the room, through two points.
struct LuxCurve: Equatable, Codable, Sendable {
    struct Point: Equatable, Codable, Sendable {
        /// Above 0.
        var lux: Double
        /// Percent.
        var brightness: Int
    }

    var dim = Point(lux: 16, brightness: 10)
    /// A guess, to be calibrated in use.
    var bright = Point(lux: 500, brightness: 90)

    /// In whole percent and never off. Between the points it's even by the
    /// logarithm of the lux, which is closer to how bright a room looks;
    /// outside them it holds the nearer point's brightness.
    func brightness(at lux: Double) -> Int {
        // Typed in, so they may be the wrong way round.
        let (low, high) = dim.lux <= bright.lux ? (dim, bright) : (bright, dim)
        let percent = if lux <= low.lux {
            Double(low.brightness)
        } else if lux >= high.lux {
            Double(high.brightness)
        } else {
            Double(low.brightness)
                + Double(high.brightness - low.brightness) * log(lux / low.lux) / log(high.lux / low.lux)
        }
        return Int(percent.rounded()).clamped(to: KeyLightAutomation.brightnessRange)
    }
}

extension RoomSensor {
    /// The first number in `text`, whatever is around it: "15.999 lx" is
    /// 15.999. The decimal separator can be a point or a comma.
    static func lux(in text: String, locale: Locale = .current) -> Double? {
        guard let number = text.firstMatch(of: /[0-9]+(?:[.,][0-9]+)*/)?.output else { return nil }
        let parts = number.split { $0 == "." || $0 == "," }
        let separators = number.filter { $0 == "." || $0 == "," }
        guard let last = separators.last, let fraction = parts.last else { return Double(number) }
        // "1,234,567" repeats its separator, so it groups thousands. "1,234"
        // could be either, so it goes by how this Mac writes numbers.
        let repeats = separators.count { $0 == last } > 1
        let looksGrouped = separators.count == 1 && fraction.count == 3 && parts[0].count <= 3
            && String(last) == locale.groupingSeparator
        if repeats || looksGrouped { return Double(parts.joined()) }
        return Double(parts.dropLast().joined() + "." + fraction)
    }
}
