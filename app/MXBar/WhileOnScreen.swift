import AppKit
import SwiftUI

/// Shows `content` only while its window is on screen, and black otherwise.
///
/// The menu bar panel's window can be hidden rather than taken down, and
/// SwiftUI doesn't send `onDisappear` to what's inside a hidden window. Taking
/// the content out of the tree does, once for each `onAppear`, so a preview in
/// here always lets go of the camera when the panel closes.
struct WhileOnScreen<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var isOnScreen = false

    var body: some View {
        ZStack {
            if isOnScreen { content } else { Color.black }
        }
        .background(WindowVisibility { isOnScreen = $0 })
    }
}

/// Tells `onChange` whether the window it's in is on screen.
private struct WindowVisibility: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> WindowVisibilityView { WindowVisibilityView() }

    func updateNSView(_ view: WindowVisibilityView, context: Context) {
        view.onChange = onChange
    }
}

private final class WindowVisibilityView: NSView {
    var onChange: ((Bool) -> Void)?
    private var observation: NSKeyValueObservation?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observation = window?.observe(\.isVisible) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.report() }
        }
        // SwiftUI may be in the middle of an update here, when its state
        // mustn't change.
        DispatchQueue.main.async { [weak self] in self?.report() }
    }

    private func report() { onChange?(window?.isVisible == true) }
}
