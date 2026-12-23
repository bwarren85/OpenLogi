import AppKit
import SwiftUI

/// Has the window it's in open where, and at the size, it was last left.
/// The main window isn't restored at launch, which would bring it back after
/// a login launch, and that leaves macOS not keeping its frame either.
struct WindowFrameMemory: NSViewRepresentable {
    let name: String

    func makeNSView(context: Context) -> NSView { Probe(name: name) }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class Probe: NSView {
        private let name: String

        init(name: String) {
            self.name = name
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used from a nib") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window.frameAutosaveName != name else { return }
            // After SwiftUI has given the window its default size and place.
            DispatchQueue.main.async { [name] in
                window.setFrameUsingName(name)
                window.setFrameAutosaveName(name)
            }
        }
    }
}
