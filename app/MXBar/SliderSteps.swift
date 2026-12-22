import Foundation

/// The values a slider can take: every `step` from the bottom of `range`.
struct SliderSteps {
    let range: ClosedRange<Double>
    let step: Double

    /// The value nearest `raw`.
    func snap(_ raw: Double) -> Double {
        let steps = ((raw - range.lowerBound) / step).rounded()
        return min(range.upperBound, max(range.lowerBound, range.lowerBound + steps * step))
    }

    /// A value typed by hand, moved to the nearest one there is. Takes a whole
    /// number, with or without `unit` after it; `nil` for anything else.
    func typed(_ text: String, unit: String) -> Double? {
        var text = text.trimmingCharacters(in: .whitespaces)
        if let range = text.range(of: unit, options: [.caseInsensitive, .backwards, .anchored]) {
            text.removeSubrange(range)
        }
        // As a thousands separator, "1,100".
        let digits = text.filter { $0 != "," && !$0.isWhitespace }
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Double(digits).map { snap($0) }
    }
}
