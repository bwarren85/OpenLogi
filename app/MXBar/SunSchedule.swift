import Foundation

/// The key light's colour temperature and brightness by time of day: the
/// evening or night value overnight, blending to the day value after sunrise
/// and back before sunset.
struct SunSchedule: Equatable, Sendable {
    /// Where to take sunrise and sunset from, in degrees; north and east are
    /// positive. Typed in by the user, so no Location permission is needed.
    struct Location: Equatable, Codable, Sendable {
        let latitude: Double
        let longitude: Double
    }

    /// Kelvin.
    var day = 5600
    var evening = 3200
    /// Percent.
    var dayBrightness = 80
    var nightBrightness = 10
    /// `nil` uses fixed times: sunrise at 07:00 and sunset at 19:00.
    var location: Location?

    static let temperatureBlend: TimeInterval = 60 * 60
    static let brightnessBlend: TimeInterval = 2 * 60 * 60
    static let fixedSunriseHour = 7
    static let fixedSunsetHour = 19

    /// The temperature for `date`, in the light's steps of 100 K. `calendar`
    /// only matters for the fixed times.
    func kelvin(at date: Date, calendar: Calendar = .current) -> Int {
        let share = daylight(at: date, blend: Self.temperatureBlend, calendar: calendar)
        let kelvin = Double(evening) + Double(day - evening) * share
        return KeyLightCommand.steppedKelvin(Int(kelvin.rounded()))
    }

    /// The brightness for `date`, in whole percent and never off.
    func brightness(at date: Date, calendar: Calendar = .current) -> Int {
        let share = daylight(at: date, blend: Self.brightnessBlend, calendar: calendar)
        let percent = Double(nightBrightness) + Double(dayBrightness - nightBrightness) * share
        return Int(percent.rounded()).clamped(to: KeyLightAutomation.brightnessRange)
    }

    /// The sun on `date`'s calendar day, whatever the time, for showing.
    func sun(onDayOf date: Date, calendar: Calendar = .current) -> Sun {
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
        return sun(near: noon, calendar: calendar)
    }

    private func sun(near date: Date, calendar: Calendar) -> Sun {
        location?.sun(near: date) ?? Self.fixedSun(on: date, calendar: calendar)
    }

    /// How far from the evening or night value (0) to the day value (1).
    private func daylight(at date: Date, blend: TimeInterval, calendar: Calendar) -> Double {
        switch sun(near: date, calendar: calendar) {
        case .staysUp: 1
        case .staysDown: 0
        case .rises(let sunrise, let sunset):
            // The smaller of the two blends, so a day too short for both
            // peaks part of the way up instead of jumping.
            max(0, min(date.timeIntervalSince(sunrise), sunset.timeIntervalSince(date), blend)) / blend
        }
    }

    private static func fixedSun(on date: Date, calendar: Calendar) -> Sun {
        func at(_ hour: Int) -> Date {
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date) ?? date
        }
        return .rises(at(fixedSunriseHour), sets: at(fixedSunsetHour))
    }
}

extension SunSchedule: Codable {
    /// One saved before brightness had a schedule takes the defaults for it.
    init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        self.init(day: try saved.decode(Int.self, forKey: .day),
                  evening: try saved.decode(Int.self, forKey: .evening),
                  location: try saved.decodeIfPresent(Location.self, forKey: .location))
        dayBrightness = try saved.decodeIfPresent(Int.self, forKey: .dayBrightness) ?? dayBrightness
        nightBrightness = try saved.decodeIfPresent(Int.self, forKey: .nightBrightness) ?? nightBrightness
    }
}

/// What the sun does on one day.
enum Sun: Equatable {
    case rises(Date, sets: Date)
    /// Polar day.
    case staysUp
    /// Polar night.
    case staysDown
}

extension SunSchedule.Location {
    /// `nil` for coordinates that aren't on the map.
    init?(checking latitude: Double, _ longitude: Double) {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.init(latitude: latitude, longitude: longitude)
    }

    /// The sun on the day whose solar noon is nearest `date`, which needs no
    /// time zone. NOAA's solar equations, worked out once for that noon: good
    /// to a few minutes, more than a lamp needs.
    func sun(near date: Date) -> Sun {
        let secondsPerDay = 86400.0
        // Noon by the sun's average pace, in days since 1970 (UTC).
        let offset = 0.5 - longitude / 360
        let meanNoon = (date.timeIntervalSince1970 / secondsPerDay - offset).rounded() + offset
        // Julian centuries since 2000.
        let t = (meanNoon + 2440587.5 - 2451545) / 36525

        let meanLongitude = radians(280.46646 + t * (36000.76983 + t * 0.0003032))
        let anomaly = radians(357.52911 + t * (35999.05029 - t * 0.0001537))
        let eccentricity = 0.016708634 - t * (0.000042037 + t * 0.0000001267)
        let center = radians(
            sin(anomaly) * (1.914602 - t * (0.004817 + t * 0.000014))
                + sin(2 * anomaly) * (0.019993 - t * 0.000101)
                + sin(3 * anomaly) * 0.000289)
        let node = radians(125.04 - t * 1934.136)
        let apparentLongitude = meanLongitude + center - radians(0.00569 + 0.00478 * sin(node))
        let tilt = radians(
            23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
                + 0.00256 * cos(node))
        let declination = asin(sin(tilt) * sin(apparentLongitude))

        // The equation of time: how far the real noon is from the average.
        let y = pow(tan(tilt / 2), 2)
        let equationOfTime = y * sin(2 * meanLongitude)
            - 2 * eccentricity * sin(anomaly)
            + 4 * eccentricity * y * sin(anomaly) * cos(2 * meanLongitude)
            - 0.5 * y * y * sin(4 * meanLongitude)
            - 1.25 * eccentricity * eccentricity * sin(2 * anomaly)
        let noon = meanNoon - equationOfTime / (2 * .pi)

        // 90.833°: the sun's upper edge on the horizon, seen through the air.
        let latitude = radians(latitude)
        let cosine = cos(radians(90.833)) / (cos(latitude) * cos(declination))
            - tan(latitude) * tan(declination)
        if cosine < -1 { return .staysUp }
        if cosine > 1 { return .staysDown }
        let halfDay = acos(cosine) / (2 * .pi)
        return .rises(
            Date(timeIntervalSince1970: (noon - halfDay) * secondsPerDay),
            sets: Date(timeIntervalSince1970: (noon + halfDay) * secondsPerDay))
    }
}

private func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
