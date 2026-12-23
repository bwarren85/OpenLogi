import SwiftUI

extension Color.Resolved {
    /// The text colour that reads on this one as a fill: white where it has
    /// 4.5:1, and black, which has it wherever white doesn't.
    var readableText: Color {
        // Relative luminance and contrast as WCAG 2 defines them.
        let luminance = 0.2126 * linearRed + 0.7152 * linearGreen + 0.0722 * linearBlue
        return 1.05 / (luminance + 0.05) >= 4.5 ? .white : .black
    }
}
