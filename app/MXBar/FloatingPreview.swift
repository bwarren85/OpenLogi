import AppKit
import Observation
import SwiftUI

/// The pop-out preview: a small floating panel that stays above other
/// windows on every desktop and over full-screen apps, until it is closed.
///
/// It shows the same capture session as the camera page, so the camera opens
/// once however many previews are visible.
@MainActor
@Observable
final class FloatingPreview: NSObject, NSWindowDelegate {
    private(set) var isShown = false

    /// Ease the panel into the nearest screen corner when it is dropped close
    /// to one.
    var snapsToCorners: Bool {
        didSet { UserDefaults.standard.set(snapsToCorners, forKey: Keys.snap) }
    }

    /// The global shortcut that shows and hides the panel.
    private(set) var shortcut: KeyCombo?
    /// Why the shortcut doesn't work, when macOS refused it.
    private(set) var shortcutProblem: String?

    @ObservationIgnored private let preview: CameraPreview
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var snapTask: Task<Void, Never>?
    /// The panel's size when the current drag began.
    @ObservationIgnored private var sizeBeforeDrag: NSSize?
    @ObservationIgnored private lazy var hotKey = GlobalHotKey { [weak self] in self?.toggle() }

    private enum Keys {
        static let snap = "floatingPreview.snapsToCorners"
        static let shortcut = "floatingPreview.shortcut"
        static let frame = "MXBarFloatingPreview"
    }

    /// Margin kept from the screen's edges when snapping or first placing.
    private static let margin: CGFloat = 16
    /// How close to a corner a drop has to be to snap.
    private static let snapDistance: CGFloat = 150

    init(preview: CameraPreview) {
        self.preview = preview
        snapsToCorners = UserDefaults.standard.bool(forKey: Keys.snap)
        super.init()
        let saved = UserDefaults.standard.data(forKey: Keys.shortcut)
            .flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) }
        setShortcut(saved ?? .defaultFloatingPreview, save: false)
    }

    func toggle() {
        isShown ? hide() : show()
    }

    func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        panel.contentView = NSHostingView(rootView: FloatingPreviewContent(controller: self)
            .environment(preview))
        updateAspectRatio(preview.activeMode)
        panel.orderFrontRegardless()
        isShown = true
    }

    func hide() {
        panel?.orderOut(nil)
        tearDown()
    }

    /// Use `combo` as the shortcut, or none.
    func setShortcut(_ combo: KeyCombo?, save: Bool = true) {
        shortcut = combo
        register(combo)
        guard save else { return }
        if let combo, let data = try? JSONEncoder().encode(combo) {
            UserDefaults.standard.set(data, forKey: Keys.shortcut)
        } else {
            UserDefaults.standard.removeObject(forKey: Keys.shortcut)
        }
    }

    /// Stop the shortcut firing, while a new one is being recorded.
    func suspendShortcut() { hotKey.register(nil) }
    func resumeShortcut() { register(shortcut) }

    private func register(_ combo: KeyCombo?) {
        if hotKey.register(combo) {
            shortcutProblem = nil
        } else if let combo {
            shortcutProblem = "Another app already uses \(combo.label). Choose a different shortcut."
        }
    }

    /// Keep the panel's shape to the stream's.
    func updateAspectRatio(_ mode: PreviewMode?) {
        guard let panel else { return }
        let size = mode.map { NSSize(width: Int($0.width), height: Int($0.height)) }
            ?? NSSize(width: 16, height: 9)
        panel.contentAspectRatio = size
        var frame = panel.frame
        let height = frame.width * size.height / size.width
        guard abs(height - frame.height) > 1 else { return }
        frame.origin.y += frame.height - height
        frame.size.height = height
        panel.setFrame(frame, display: true)
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        tearDown()
    }

    func windowWillMove(_ notification: Notification) {
        if sizeBeforeDrag == nil { sizeBeforeDrag = panel?.frame.size }
    }

    func windowDidMove(_ notification: Notification) {
        guard snapsToCorners else { sizeBeforeDrag = nil; return }
        // Snap once the drag has settled, not on every step of it.
        snapTask?.cancel()
        snapTask = Task { [weak self] in
            // Wait for the drop: the mouse button up and the panel still.
            repeat {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
            } while NSEvent.pressedMouseButtons != 0
            self?.snapToNearestCorner()
        }
    }

    // MARK: Private

    /// Removing the content ends this panel's share of the capture session.
    private func tearDown() {
        snapTask?.cancel()
        panel?.contentView = nil
        isShown = false
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 225),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: true)
        panel.title = "MX Brio Preview"
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.minSize = NSSize(width: 200, height: 112)
        // Keep it out of screenshots and screen sharing.
        panel.sharingType = .none
        panel.delegate = self
        if !panel.setFrameUsingName(Keys.frame) {
            placeInBottomRightCorner(panel)
        }
        panel.setFrameAutosaveName(Keys.frame)
        return panel
    }

    private func placeInBottomRightCorner(_ panel: NSPanel) {
        guard let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - Self.margin,
                                     y: visible.minY + Self.margin))
    }

    /// Move the panel into the corner it was dropped near: within
    /// `snapDistance` of a side and of the top or bottom, or past them.
    private func snapToNearestCorner() {
        guard let panel, let visible = panel.screen?.visibleFrame else { return }
        let frame = panel.frame
        // macOS's window tiling may have resized the panel during the drag;
        // the snap puts back the size it had.
        let size = sizeBeforeDrag ?? frame.size
        sizeBeforeDrag = nil
        let left = frame.minX - visible.minX
        let right = visible.maxX - frame.maxX
        let bottom = frame.minY - visible.minY
        let top = visible.maxY - frame.maxY
        guard min(left, right) < Self.snapDistance, min(bottom, top) < Self.snapDistance else { return }
        let inset = Self.margin
        let target = NSRect(
            x: left < right ? visible.minX + inset : visible.maxX - size.width - inset,
            y: bottom < top ? visible.minY + inset : visible.maxY - size.height - inset,
            width: size.width,
            height: size.height)
        guard !NSEqualRects(target.integral, frame.integral) else { return }
        panel.setFrame(target, display: true,
                       animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
}

/// The panel's content: the preview filling it, with mirror and grid buttons
/// on hover.
private struct FloatingPreviewContent: View {
    @Environment(CameraPreview.self) private var preview
    let controller: FloatingPreview
    @State private var hovering = false

    var body: some View {
        LivePreview(gravity: .resizeAspectFill)
            .ignoresSafeArea()
            // The buttons exist only while hovering.
            .accessibilityAction(named: "Mirror") { preview.mirrored.toggle() }
            .accessibilityAction(named: "Grid") { preview.showsGrid.toggle() }
            .overlay(alignment: .bottomTrailing) {
                if hovering {
                    controls
                        .padding(8)
                        .transition(.opacity)
                }
            }
            .onHover { inside in
                withAnimation(.easeOut(duration: 0.15)) { hovering = inside }
            }
            .onChange(of: preview.activeMode) { _, mode in
                controller.updateAspectRatio(mode)
            }
    }

    private var controls: some View {
        @Bindable var preview = preview
        return HStack(spacing: 2) {
            Toggle(isOn: $preview.mirrored) {
                Label("Mirror", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
            }
            .help("Mirror the preview")
            Toggle(isOn: $preview.showsGrid) {
                Label("Grid", systemImage: "squareshape.split.3x3")
            }
            .help("Show a framing grid")
        }
        .toggleStyle(.button)
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: .capsule)
    }
}
