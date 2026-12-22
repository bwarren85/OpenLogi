import Foundation

/// A location as it's being typed into Settings, which may not be one yet.
struct LocationEntry: Equatable {
    var latitude = ""
    var longitude = ""

    enum Reading: Equatable {
        /// Nothing typed: no location.
        case empty
        /// One field is still empty.
        case incomplete
        /// Not numbers, or not on the map.
        case unusable
        case location(SunSchedule.Location)
    }

    init(latitude: String = "", longitude: String = "") {
        self.latitude = latitude
        self.longitude = longitude
    }

    init(_ location: SunSchedule.Location?) {
        guard let location else { return }
        latitude = "\(location.latitude)"
        longitude = "\(location.longitude)"
    }

    var reading: Reading {
        let latitude = latitude.trimmingCharacters(in: .whitespaces)
        let longitude = longitude.trimmingCharacters(in: .whitespaces)
        if latitude.isEmpty, longitude.isEmpty { return .empty }
        if latitude.isEmpty || longitude.isEmpty { return .incomplete }
        guard let latitude = Self.degrees(latitude), let longitude = Self.degrees(longitude),
              let location = SunSchedule.Location(checking: latitude, longitude) else { return .unusable }
        return .location(location)
    }

    /// Takes a decimal comma or point, and the minus sign some sites use.
    private static func degrees(_ text: String) -> Double? {
        let plain = text.replacing(",", with: ".").replacing("\u{2212}", with: "-")
        // `Double` would also take "nan", "1e2" and "0x10".
        guard plain.allSatisfy({ "+-.0123456789".contains($0) }) else { return nil }
        return Double(plain)
    }
}
