import Foundation

/// When the sun rises and sets on one day, in minutes after midnight by the
/// clock. Sunset can come first by the clock, for a place far from the Mac's
/// time zone.
struct SunTimes: Equatable, Sendable {
    let sunrise: Double
    let sunset: Double

    /// 07:00 and 19:00, for when the sun's times aren't known.
    static let fixed = SunTimes(sunrise: 7 * 60, sunset: 19 * 60)

    fileprivate var dayLength: Double { LightCurve.wrapped(sunset - sunrise) }
}

/// The key light's brightness and temperature through the day: a few points,
/// each a distance from sunrise or sunset, joined by a smooth curve. The light
/// and the chart both read `level(at:sun:)`, so the light follows exactly what
/// is drawn.
struct LightCurve: Equatable, Sendable {
    struct Point: Equatable, Codable, Identifiable, Sendable {
        enum Anchor: String, Codable, Sendable {
            case sunrise, sunset
        }

        /// Unique within its curve.
        let id: Int
        fileprivate(set) var anchor: Anchor
        /// Negative is before the anchor.
        fileprivate(set) var offsetMinutes: Int
        /// Percent.
        fileprivate(set) var brightness: Int
        fileprivate(set) var kelvin: Int
    }

    /// Unrounded, for drawing. The light gets the nearest value it has.
    struct Level: Equatable, Sendable {
        var brightness: Double
        var kelvin: Double

        var percent: Int { Int(brightness.rounded()).clamped(to: KeyLightAutomation.brightnessRange) }
        var steppedKelvin: Int { KeyLightCommand.steppedKelvin(Int(kelvin.rounded())) }
    }

    struct Placed: Equatable {
        let point: Point
        /// After midnight by the clock.
        let minute: Double
    }

    static let pointLimits = 2...12
    /// The closest two points may be put, in minutes.
    static let minimumGap = 15.0
    static let dayMinutes = 1440.0

    private(set) var points: [Point]

    /// `nil` for too few or too many points, or two with one id.
    init?(_ points: [Point]) {
        guard Self.pointLimits.contains(points.count), Set(points.map(\.id)).count == points.count else { return nil }
        self.points = points.map { point in
            var point = point
            point.brightness = point.brightness.clamped(to: KeyLightAutomation.brightnessRange)
            point.kelvin = KeyLightCommand.steppedKelvin(point.kelvin)
            return point
        }
    }

    /// The curve a new setup starts with, and Reset Curve returns to. The
    /// temperature follows the sun's height the way Home Assistant's Adaptive
    /// Lighting does: warmest at the horizon, rising as one minus the square
    /// of the distance from noon, here for a twelve-hour day between 3200 and
    /// 5600 K. The brightness rises with it from 10% overnight to 95%. Apple
    /// publishes no figures for the Home app's Adaptive Lighting.
    init() {
        let rise: [(offset: Int, brightness: Int, kelvin: Int)] = [
            (-30, 10, 3200), (30, 35, 3600), (90, 60, 4300), (180, 82, 5000), (300, 95, 5600),
        ]
        let morning = rise.enumerated().map { index, step in
            Point(id: index, anchor: .sunrise, offsetMinutes: step.offset, brightness: step.brightness, kelvin: step.kelvin)
        }
        // The evening is the morning backwards.
        let evening = rise.reversed().enumerated().map { index, step in
            Point(id: rise.count + index, anchor: .sunset, offsetMinutes: -step.offset,
                  brightness: step.brightness, kelvin: step.kelvin)
        }
        points = morning + evening
    }

    /// What `init()` gave before the curve above: four points, from 10% and
    /// 3200 K to 80% and 5600 K. A saved curve still equal to it was never
    /// changed, so it's replaced.
    static let firstDefault = LightCurve(day: 5600, evening: 3200, dayBrightness: 80, nightBrightness: 10)

    /// From a value by day and one by night: the night's at sunrise and
    /// sunset, the day's from two hours after sunrise to two before sunset.
    init(day: Int, evening: Int, dayBrightness: Int, nightBrightness: Int) {
        let brightness = [nightBrightness, dayBrightness].map { $0.clamped(to: KeyLightAutomation.brightnessRange) }
        let kelvin = [evening, day].map(KeyLightCommand.steppedKelvin)
        func point(_ id: Int, _ anchor: Point.Anchor, _ offset: Int, day: Int) -> Point {
            Point(id: id, anchor: anchor, offsetMinutes: offset, brightness: brightness[day], kelvin: kelvin[day])
        }
        points = [point(0, .sunrise, 0, day: 0), point(1, .sunrise, 120, day: 1),
                  point(2, .sunset, -120, day: 1), point(3, .sunset, 0, day: 0)]
    }

    // MARK: Reading it

    /// The curve at `minute` after midnight. Monotone cubic interpolation
    /// (Fritsch and Carlson's) round the clock: it passes through every point
    /// and never goes above or below the two it's between.
    func level(at minute: Double, sun: SunTimes) -> Level {
        let placed = placed(sun)
        let count = placed.count
        var time = Self.wrapped(minute)
        // Before the day's first point is still the last one's stretch.
        if time < placed[0].minute { time += Self.dayMinutes }
        let from = placed.lastIndex { $0.minute <= time } ?? 0

        func start(_ index: Int) -> Double { placed[index].minute }
        func length(_ index: Int) -> Double {
            index == count - 1 ? start(0) + Self.dayMinutes - start(index) : start(index + 1) - start(index)
        }
        func value(_ key: KeyPath<Point, Int>) -> Double {
            func y(_ index: Int) -> Double { Double(placed[index % count].point[keyPath: key]) }
            func slope(_ index: Int) -> Double {
                length(index) > 0 ? (y(index + 1) - y(index)) / length(index) : 0
            }
            /// Flat at a peak or a dip; elsewhere no steeper than keeps the
            /// curve between its points.
            func tangent(_ index: Int) -> Double {
                let before = slope((index + count - 1) % count), after = slope(index % count)
                guard before * after > 0 else { return 0 }
                let steepest = 3 * min(abs(before), abs(after))
                return min(steepest, max(-steepest, (before + after) / 2))
            }
            let width = length(from)
            guard width > 0 else { return y(from) }
            let u = (time - start(from)) / width, v = 1 - u
            let climb = (y(from + 1) - y(from)) * u * u * (3 - 2 * u)
            return y(from) + climb + u * v * width * (v * tangent(from) - u * tangent(from + 1))
        }
        return Level(brightness: value(\.brightness), kelvin: value(\.kelvin))
    }

    /// The points where they fall on a day with this sun, in order. On a day
    /// or a night too short for the distances set, they close up in
    /// proportion instead of passing each other.
    func placed(_ sun: SunTimes) -> [Placed] {
        let scale = squeeze(sun)
        return points.map { point in
            let offset = Double(point.offsetMinutes) * (point.isByDay ? scale.day : scale.night)
            return Placed(point: point, minute: Self.wrapped(sun[point.anchor] + offset))
        }
        .sorted { ($0.minute, $0.point.id) < ($1.minute, $1.point.id) }
    }

    func point(_ id: Int) -> Point? { points.first { $0.id == id } }

    /// The point nearest a time of day.
    func nearest(to minute: Double, sun: SunTimes) -> Point? {
        placed(sun).min { Self.distance($0.minute, minute) < Self.distance($1.minute, minute) }?.point
    }

    func minute(of id: Int, sun: SunTimes) -> Double? {
        placed(sun).first { $0.point.id == id }?.minute
    }

    // MARK: Changing it

    /// Moves a point as near to `minute` as its neighbours and midnight allow.
    mutating func move(_ id: Int, to minute: Double, sun: SunTimes) {
        let placed = placed(sun)
        guard let index = placed.firstIndex(where: { $0.point.id == id }) else { return }
        let previous = index > 0 ? placed[index - 1].minute : placed[placed.count - 1].minute - Self.dayMinutes
        let next = index < placed.count - 1 ? placed[index + 1].minute : placed[0].minute + Self.dayMinutes
        let low = max(0, previous + Self.minimumGap), high = min(Self.dayMinutes - 1, next - Self.minimumGap)
        guard low <= high else { return }
        place(id, at: min(high, max(low, minute)), sun: sun)
    }

    mutating func setBrightness(_ percent: Int, of id: Int) {
        change(id) { $0.brightness = percent.clamped(to: KeyLightAutomation.brightnessRange) }
    }

    mutating func setKelvin(_ kelvin: Int, of id: Int) {
        change(id) { $0.kelvin = KeyLightCommand.steppedKelvin(kelvin) }
    }

    var canAdd: Bool { points.count < Self.pointLimits.upperBound }
    var canRemove: Bool { points.count > Self.pointLimits.lowerBound }

    /// Adds a point on the curve as it is, and returns its id. `nil` when the
    /// curve is full or another point is too close.
    @discardableResult
    mutating func add(at minute: Double, sun: SunTimes) -> Int? {
        guard canAdd, placed(sun).allSatisfy({ Self.distance($0.minute, minute) >= Self.minimumGap }) else { return nil }
        return insert(level(at: minute, sun: sun), at: minute, sun: sun)
    }

    mutating func remove(_ id: Int) {
        guard canRemove else { return }
        points.removeAll { $0.id == id }
    }

    /// How near a point has to be for a kept level to move it.
    static let keepRadius = 45.0

    /// The curve after keeping a level set by hand at `minute`; `nil` is a
    /// value the curve still gave. It moves the nearest point there when
    /// that's close by, or when the curve is full, and adds one otherwise. A
    /// level night stays level: both its ends take what's kept.
    func keeping(brightness: Int?, kelvin: Int?, at minute: Double, sun: SunTimes) -> LightCurve {
        let usual = level(at: minute, sun: sun)
        var kept = self
        func set(_ id: Int) {
            kept.setBrightness(brightness ?? usual.percent, of: id)
            kept.setKelvin(kelvin ?? usual.steppedKelvin, of: id)
        }
        if keepsWholeNight(at: minute, sun: sun) {
            let night = night(sun)
            // After dark but just outside it, the night starts or ends here.
            if !night.contains(minute), let end = pointToMove(to: minute, sun: sun) {
                kept.place(end, at: minute, sun: sun)
            }
            set(night.start.point.id)
            set(night.end.point.id)
        } else if let id = pointToMove(to: minute, sun: sun) {
            kept.place(id, at: minute, sun: sun)
            set(id)
        } else {
            set(kept.insert(usual, at: minute, sun: sun))
        }
        return kept
    }

    /// Whether keeping a level at `minute` changes the whole night. It does
    /// when the night is level and `minute` is in it, or when the sun is down
    /// and keeping would move one of its ends, which would leave it uneven.
    func keepsWholeNight(at minute: Double, sun: SunTimes) -> Bool {
        let night = night(sun)
        guard night.isLevel else { return false }
        if night.contains(minute) { return true }
        guard Self.wrapped(minute - sun.sunrise) >= sun.dayLength,
              let moved = pointToMove(to: minute, sun: sun) else { return false }
        return moved == night.start.point.id || moved == night.end.point.id
    }

    /// The stretch over midnight, from the day's last point to its first.
    private struct Night {
        let start: Placed
        let end: Placed

        var isLevel: Bool {
            start.point.brightness == end.point.brightness && start.point.kelvin == end.point.kelvin
        }

        func contains(_ minute: Double) -> Bool { minute >= start.minute || minute <= end.minute }
    }

    private func night(_ sun: SunTimes) -> Night {
        let placed = placed(sun)
        return Night(start: placed[placed.count - 1], end: placed[0])
    }

    /// The point a level kept at `minute` moves; `nil` when it adds one.
    private func pointToMove(to minute: Double, sun: SunTimes) -> Int? {
        guard let nearest = nearest(to: minute, sun: sun), let place = self.minute(of: nearest.id, sun: sun),
              !canAdd || Self.distance(place, minute) <= Self.keepRadius else { return nil }
        return nearest.id
    }

    /// Where there's most room for another point.
    func middleOfWidestGap(_ sun: SunTimes) -> Double {
        let minutes = placed(sun).map(\.minute)
        let gaps = zip(minutes, minutes.dropFirst() + [minutes[0] + Self.dayMinutes])
        let widest = gaps.max { $0.1 - $0.0 < $1.1 - $1.0 } ?? (0, 0)
        return Self.wrapped((widest.0 + widest.1) / 2)
    }

    private mutating func insert(_ level: Level, at minute: Double, sun: SunTimes) -> Int {
        let id = (points.map(\.id).max() ?? -1) + 1
        // Placed properly on the next line.
        points.append(Point(id: id, anchor: .sunrise, offsetMinutes: 0,
                            brightness: level.percent, kelvin: level.steppedKelvin))
        place(id, at: minute, sun: sun, others: Self.positions(placed(sun), except: id))
        return id
    }

    private mutating func change(_ id: Int, _ change: (inout Point) -> Void) {
        guard let index = points.firstIndex(where: { $0.id == id }) else { return }
        change(&points[index])
    }

    // MARK: Distances from the sun

    /// Anchors a point to whichever of sunrise and sunset is nearer. If the
    /// distances no longer fit this day, every point is anchored again where
    /// it's drawn, so none of the others moves.
    private mutating func place(_ id: Int, at minute: Double, sun: SunTimes, others: [Int: Double]? = nil) {
        let others = others ?? Self.positions(placed(sun), except: id)
        anchor(id, at: minute, sun: sun)
        let scale = squeeze(sun)
        guard scale.day < 1 || scale.night < 1 else { return }
        for (id, minute) in others { anchor(id, at: minute, sun: sun) }
    }

    private static func positions(_ placed: [Placed], except id: Int) -> [Int: Double] {
        Dictionary(uniqueKeysWithValues: placed.filter { $0.point.id != id }.map { ($0.point.id, $0.minute) })
    }

    private mutating func anchor(_ id: Int, at minute: Double, sun: SunTimes) {
        let nearest = [Point.Anchor.sunrise, .sunset]
            .map { (anchor: $0, offset: Self.signedDistance(from: sun[$0], to: minute)) }
            .min { abs($0.offset) < abs($1.offset) }
        guard let nearest else { return }
        change(id) {
            $0.anchor = nearest.anchor
            $0.offsetMinutes = Int(nearest.offset.rounded())
        }
    }

    /// How much of their distance from the sun the points by day and by night
    /// keep: 1 unless the day or the night is too short for them.
    private func squeeze(_ sun: SunTimes) -> (day: Double, night: Double) {
        func scale(byDay: Bool, in length: Double) -> Double {
            let reach = [Point.Anchor.sunrise, .sunset].map { anchor in
                points.filter { $0.anchor == anchor && $0.isByDay == byDay }
                    .map { Double(abs($0.offsetMinutes)) }.max() ?? 0
            }.reduce(0, +)
            let room = max(length - Self.minimumGap, length / 2)
            return reach > room ? room / reach : 1
        }
        let day = sun.dayLength
        return (scale(byDay: true, in: day), scale(byDay: false, in: Self.dayMinutes - day))
    }

    /// The time nearest `minute` that's a round distance from the sun, for
    /// placing a point by hand.
    static func snapped(_ minute: Double, sun: SunTimes) -> Double {
        let offset = [sun.sunrise, sun.sunset].map { signedDistance(from: $0, to: minute) }
            .min { abs($0) < abs($1) } ?? 0
        return minute - offset + (offset / placeStep).rounded() * placeStep
    }

    /// The steps a point is placed in by hand, in minutes.
    static let placeStep = 5.0

    // MARK: Round the clock

    fileprivate static func wrapped(_ minute: Double) -> Double {
        let minute = minute.truncatingRemainder(dividingBy: dayMinutes)
        return minute < 0 ? minute + dayMinutes : minute
    }

    /// The short way round, negative for earlier.
    private static func signedDistance(from start: Double, to end: Double) -> Double {
        let ahead = wrapped(end - start)
        return ahead > dayMinutes / 2 ? ahead - dayMinutes : ahead
    }

    private static func distance(_ a: Double, _ b: Double) -> Double { abs(signedDistance(from: a, to: b)) }
}

private extension SunTimes {
    subscript(_ anchor: LightCurve.Point.Anchor) -> Double {
        switch anchor {
        case .sunrise: sunrise
        case .sunset: sunset
        }
    }
}

private extension LightCurve.Point {
    /// Between sunrise and sunset, rather than overnight. One right at either
    /// has no distance to close up, so it doesn't matter which.
    var isByDay: Bool { (anchor == .sunrise) == (offsetMinutes > 0) }
}

extension LightCurve: Codable {
    private enum CodingKeys: CodingKey { case points }

    init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        guard let curve = Self(try saved.decode([Point].self, forKey: .points)) else {
            throw DecodingError.dataCorruptedError(forKey: .points, in: saved,
                                                   debugDescription: "Not between 2 and 8 distinct points")
        }
        self = curve
    }
}

// MARK: Words

extension LightCurve.Point {
    /// Where it is in the day, such as "2 h 35 min before sunset".
    var place: String {
        guard offsetMinutes != 0 else { return "At \(anchor.rawValue)" }
        let (hours, minutes) = abs(offsetMinutes).quotientAndRemainder(dividingBy: 60)
        let distance = [hours > 0 ? "\(hours) h" : nil, minutes > 0 ? "\(minutes) min" : nil]
            .compactMap(\.self).joined(separator: " ")
        return "\(distance) \(offsetMinutes < 0 ? "before" : "after") \(anchor.rawValue)"
    }

    /// For VoiceOver.
    var spoken: String { "\(place), \(brightness) percent, \(kelvin) Kelvin" }
}
