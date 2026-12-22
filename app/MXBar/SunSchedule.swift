import Foundation

/// The key light's brightness and temperature by time of day: a curve, and the
/// place whose sunrise and sunset it moves with.
struct SunSchedule: Equatable, Sendable {
    /// Where to take sunrise and sunset from, in degrees; north and east are
    /// positive.
    struct Location: Equatable, Codable, Sendable {
        let latitude: Double
        let longitude: Double
        /// As the city search gave it. `nil` for one typed in as coordinates,
        /// which MXBar used to ask for.
        var name: String?
    }

    var curve = LightCurve()
    /// `nil` uses fixed times: sunrise at 07:00 and sunset at 19:00.
    var location: Location?

    /// The curve's level for `date`, to the minute.
    func level(at date: Date, calendar: Calendar = .current) -> LightCurve.Level {
        curve.level(at: Self.minute(of: date, calendar: calendar), sun: sunTimes(onDayOf: date, calendar: calendar))
    }

    /// The temperature for `date`, in the light's steps of 100 K.
    func kelvin(at date: Date, calendar: Calendar = .current) -> Int {
        level(at: date, calendar: calendar).steppedKelvin
    }

    /// The brightness for `date`, in whole percent and never off.
    func brightness(at date: Date, calendar: Calendar = .current) -> Int {
        level(at: date, calendar: calendar).percent
    }

    /// The sun on `date`'s calendar day, whatever the time. `nil` without a
    /// location.
    func sun(onDayOf date: Date, calendar: Calendar = .current) -> Sun? {
        location?.sun(near: calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date)
    }

    /// When the curve takes the sun to rise and set on `date`'s calendar day.
    /// The fixed times stand in without a location, and on a day the sun
    /// doesn't rise or doesn't set.
    func sunTimes(onDayOf date: Date, calendar: Calendar = .current) -> SunTimes {
        guard case .rises(let sunrise, let sunset) = sun(onDayOf: date, calendar: calendar) else { return .fixed }
        return SunTimes(sunrise: Self.minute(of: sunrise, calendar: calendar),
                        sunset: Self.minute(of: sunset, calendar: calendar))
    }

    /// Whole minutes after midnight by the clock.
    static func minute(of date: Date, calendar: Calendar = .current) -> Double {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return Double((time.hour ?? 0) * 60 + (time.minute ?? 0))
    }
}

extension SunSchedule {
    /// What was saved before there was a curve: a value by day and one by
    /// night. The first version had no brightness.
    private struct Saved: Decodable {
        let day: Int
        let evening: Int
        let dayBrightness: Int?
        let nightBrightness: Int?
        let location: Location?
    }

    init?(migrating data: Data) {
        guard let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        curve = LightCurve(day: saved.day, evening: saved.evening,
                           dayBrightness: saved.dayBrightness ?? 80, nightBrightness: saved.nightBrightness ?? 10)
        location = saved.location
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
    init?(checking latitude: Double, _ longitude: Double, name: String? = nil) {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.init(latitude: latitude, longitude: longitude, name: name)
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
