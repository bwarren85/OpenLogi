import SwiftUI

/// The camera's picture again, blurred and dimmed until only its colours are
/// left, to fill the window behind the stage. Clear while there's no picture
/// and under Reduce Transparency, so what's behind it shows instead.
///
/// It's another layer on the preview's own session, as each `LivePreview` is:
/// no second session, no change to the camera's format, and no say in when
/// the camera runs.
struct PictureGlow: View {
    @Environment(CameraPreview.self) private var preview
    @Environment(\.showsLivePreview) private var isShowing
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private static let blur: CGFloat = 80
    /// Enough for text on the clearest glass to stay above 4.5:1 over a white
    /// picture in dark appearance, and over a black one in light.
    private static let dimming = (dark: Color.black.opacity(0.72), light: Color.white.opacity(0.7))

    var body: some View {
        if !reduceTransparency {
            // The page stays, hidden, while the floating preview may keep the
            // camera running.
            let isRunning = preview.status == .running && isShowing
            PreviewLayer(session: preview.session, isRunning: isRunning, mirrored: preview.mirrored, gravity: .resizeAspectFill)
                // Past the window's edges, where the blur would pick up black.
                .padding(-Self.blur * 2)
                .blur(radius: Self.blur, opaque: true)
                .overlay { scheme == .dark ? Self.dimming.dark : Self.dimming.light }
                .clipped()
                .opacity(isRunning ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: LivePreview.crossFade), value: isRunning)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
