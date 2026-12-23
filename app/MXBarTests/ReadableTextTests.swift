import SwiftUI
import Testing

/// Text on the user's accent colour, whichever they choose.
struct ReadableTextTests {
    private static let shades = stride(from: Float(0), through: 1, by: 0.1)

    private static func contrast(_ one: Color.Resolved, _ other: Color.Resolved) -> Float {
        func luminance(_ color: Color.Resolved) -> Float {
            0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
        }
        let (darker, lighter) = (min(luminance(one), luminance(other)), max(luminance(one), luminance(other)))
        return (lighter + 0.05) / (darker + 0.05)
    }

    @Test func textReachesTheMinimumContrastOnEveryColour() {
        let white = Color.Resolved(red: 1, green: 1, blue: 1), black = Color.Resolved(red: 0, green: 0, blue: 0)
        for red in Self.shades {
            for green in Self.shades {
                for blue in Self.shades {
                    let fill = Color.Resolved(red: red, green: green, blue: blue)
                    let text = fill.readableText == .white ? white : black
                    #expect(Self.contrast(text, fill) >= 4.5, "\(red) \(green) \(blue)")
                }
            }
        }
    }

    @Test func textIsWhiteOnlyWhereWhiteReads() {
        // The default blue leaves white at about 4:1.
        #expect(Color.Resolved(red: 0, green: 0.478, blue: 1).readableText == .black)
        #expect(Color.Resolved(red: 0.584, green: 0.239, blue: 0.588).readableText == .white)
    }
}
