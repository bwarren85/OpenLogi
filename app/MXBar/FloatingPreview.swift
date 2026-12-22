import AppKit
import Observation
import SwiftUI

/// The pop-out preview: a small floating panel that stays above other
/// windows on every desktop and over full-screen apps, until it is closed. It
/// handles like the system's picture in picture: drag it from anywhere, and
/// it springs to a corner of the screen when it's let go.
///
/// It shows the same capture session as the camera page, so the camera opens
/// once however many previews are visible.
@MainActor
@Observable
final class FloatingPreview: NSObject, NSWindowDelegate {
    private(set) var isShown = false

    /// Send the panel to a screen corner when it's let go. Otherwise it stays
    /// where it was dropped.
    var snapsToCorners: Bool {
        didSet {
            UserDefaults.standard.set(snapsToCorners, forKey: Keys.snap)
            if snapsToCorners { settle() }
        }
    }

    /// The global shortcut that shows and hides the panel.
    private(set) var shortcut: KeyCombo?
    /// Why the shortcut doesn't work, when macOS refused it.
    private(set) var shortcutProblem: String?

    @ObservationIgnored private let preview: CameraPreview
    @ObservationIgnored private var panel: FloatingPanel?
    @ObservationIgnored private let spring = WindowSpring()
    /// The corner it's in, or on its way to.
    @ObservationIgnored private var corner: ScreenCorner {
        didSet { UserDefaults.standard.set(corner.rawValue, forKey: Keys.corner) }
    }
    @ObservationIgnored private lazy var hotKey = GlobalHotKey { [weak self] in self?.toggle() }

    private enum Keys {
        static let snap = "floatingPreview.snapsToCorners"
        static let shortcut = "floatingPreview.shortcut"
        static let frame = "MXBarFloatingPreview"
        static let corner = "floatingPreview.corner"
    }

    /// The panel's corner radius. To be tuned by eye.
    fileprivate static let cornerRadius: CGFloat = 16

    init(preview: CameraPreview) {
        self.preview = preview
        let defaults = UserDefaults.standard
        snapsToCorners = defaults.object(forKey: Keys.snap) as? Bool ?? true
        corner = defaults.string(forKey: Keys.corner).flatMap(ScreenCorner.init) ?? .bottomRight
        super.init()
        let saved = UserDefaults.standard.data(forKey: Keys.shortcut)
            .flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) }
        setShortcut(saved ?? .defaultFloatingPreview, save: false)
        // A display came or went, or the Dock moved.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.putInPlace() }
        }
    }

    func toggle() {
        isShown ? hide() : show()
    }

    func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        panel.contentView = FirstClickHostingView(rootView: FloatingPreviewContent(controller: self)
            .environment(preview))
        isShown = true
        updateAspectRatio(preview.activeMode)
        putInPlace()
        panel.orderFrontRegardless()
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
        spring.stop()
        panel.setFrame(frame, display: true)
        if !panel.isDragging { putInPlace() }
        panel.invalidateShadow()
    }

    // MARK: Where it sits

    /// The panel was let go, moving at `velocity`: send it to the corner it
    /// was heading for.
    private func settle(velocity: CGVector = .zero) {
        guard isShown, let panel else { return }
        guard snapsToCorners, let area = usableArea else { return save() }
        let snap = CornerSnap(area: area)
        corner = snap.corner(for: panel.frame, velocity: velocity)
        move(to: snap.frame(for: corner, size: panel.frame.size), velocity: velocity)
    }

    /// Spring to `target`, or go straight there under Reduce Motion.
    private func move(to target: NSRect, velocity: CGVector = .zero) {
        guard let panel, target != panel.frame else { return save() }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.setFrame(target, display: true)
            return save()
        }
        spring.move(panel, to: target, velocity: velocity) { [weak self] in self?.save() }
    }

    /// Put the panel where it belongs without any motion: in its corner, or
    /// where it was left if that's still on a screen.
    private func putInPlace() {
        guard isShown, let panel, !panel.isDragging, let area = usableArea else { return }
        guard snapsToCorners || !area.intersects(panel.frame) else { return }
        spring.stop()
        panel.setFrame(CornerSnap(area: area).frame(for: corner, size: panel.frame.size), display: true)
        save()
    }

    /// What windows can use of the screen the panel is on.
    private var usableArea: CGRect? {
        guard let panel else { return nil }
        let screens = NSScreen.screens
        return CornerSnap.screen(for: panel.frame, among: screens.map(\.frame)).map { screens[$0].visibleFrame }
    }

    /// Remember where it came to rest, for the next time and the next launch.
    private func save() { panel?.saveFrame(usingName: Keys.frame) }

    // MARK: NSWindowDelegate

    func windowWillStartLiveResize(_ notification: Notification) {
        spring.stop()
        // The press that began it isn't a drag.
        panel?.forgetPress()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard let panel else { return }
        panel.invalidateShadow()
        guard snapsToCorners, let area = usableArea else { return save() }
        move(to: CornerSnap(area: area).frame(for: corner, size: panel.frame.size))
    }

    // MARK: Private

    /// Removing the content ends this panel's share of the capture session.
    private func tearDown() {
        spring.stop()
        panel?.contentView = nil
        isShown = false
    }

    private func makePanel() -> FloatingPanel {
        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 225),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: true)
        panel.title = "MX Brio Preview"
        // The content draws the rounded shape; the shadow follows it.
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // The panel moves itself, so it knows how fast it was let go, and
        // macOS doesn't offer to tile it at the screen's edges.
        panel.isMovable = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.animationBehavior = .none
        panel.minSize = NSSize(width: 200, height: 112)
        // Keep it out of screenshots and screen sharing.
        panel.sharingType = .none
        panel.delegate = self
        panel.onPress = { [weak self] in self?.spring.stop() }
        panel.onRelease = { [weak self] in self?.settle(velocity: $0) }
        if !panel.setFrameUsingName(Keys.frame),
           let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            panel.setFrame(CornerSnap(area: area).frame(for: corner, size: panel.frame.size), display: false)
        }
        return panel
    }
}

/// A borderless panel that can be dragged from anywhere in it, buttons
/// included. A press that doesn't move is an ordinary click.
private final class FloatingPanel: NSPanel {
    /// Pressed: anything moving the panel should stop.
    var onPress: (() -> Void)?
    /// Let go, with the speed it was moving at.
    var onRelease: ((CGVector) -> Void)?
    private(set) var isDragging = false

    /// Where the pointer and the panel were when it was pressed.
    private var press: (pointer: CGPoint, origin: CGPoint)?
    private var track = DragTrack()

    /// How far the pointer moves before it's a drag.
    private static let slop: CGFloat = 3

    override var canBecomeKey: Bool { true }

    /// It may go past the edges while it's dragged, and under the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func forgetPress() {
        press = nil
        isDragging = false
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            onPress?()
            press = (NSEvent.mouseLocation, frame.origin)
            isDragging = false
            track = DragTrack()
            track.add(NSEvent.mouseLocation, at: event.timestamp)
            super.sendEvent(event)
        case .leftMouseDragged:
            guard let press else { return super.sendEvent(event) }
            // Not the event's location, which is in the window being moved.
            let pointer = NSEvent.mouseLocation
            let moved = CGVector(dx: pointer.x - press.pointer.x, dy: pointer.y - press.pointer.y)
            guard isDragging || hypot(moved.dx, moved.dy) > Self.slop else { return super.sendEvent(event) }
            isDragging = true
            track.add(pointer, at: event.timestamp)
            setFrameOrigin(CGPoint(x: press.origin.x + moved.dx, y: press.origin.y + moved.dy))
        case .leftMouseUp:
            guard press != nil else { return super.sendEvent(event) }
            let wasDragging = isDragging
            forgetPress()
            // A button the drag began on is let go of without being clicked.
            super.sendEvent(wasDragging ? event.movedOutside ?? event : event)
            onRelease?(wasDragging ? track.velocity(at: event.timestamp) : .zero)
        default:
            super.sendEvent(event)
        }
    }
}

private extension NSEvent {
    /// The same mouse event, far from anything in its window.
    var movedOutside: NSEvent? {
        .mouseEvent(with: type, location: NSPoint(x: -10_000, y: -10_000), modifierFlags: modifierFlags,
                    timestamp: timestamp, windowNumber: windowNumber, context: nil,
                    eventNumber: eventNumber, clickCount: clickCount, pressure: pressure)
    }
}

/// Buttons work on the first click, though the panel is hardly ever the key
/// window.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Moves a window on a spring, in step with its display.
@MainActor
private final class WindowSpring: NSObject {
    /// Quick, with a slight bounce, as the system's picture in picture. To be
    /// tuned by eye.
    private static let spring = Spring(duration: 0.4, bounce: 0.15)

    private struct Motion {
        let window: NSWindow
        let from: NSRect
        let to: NSRect
        let velocity: CGVector
        let start: TimeInterval
        let duration: TimeInterval
        let done: () -> Void
    }

    private var motion: Motion?
    private var link: CADisplayLink?

    /// `velocity` is what the window is already moving at, in points a second.
    func move(_ window: NSWindow, to target: NSRect, velocity: CGVector, then done: @escaping () -> Void) {
        stop()
        let from = window.frame
        // Until it's within half a point.
        let duration = max(
            Self.spring.settlingDuration(target: target.minX - from.minX, initialVelocity: velocity.dx, epsilon: 0.5),
            Self.spring.settlingDuration(target: target.minY - from.minY, initialVelocity: velocity.dy, epsilon: 0.5))
        motion = Motion(window: window, from: from, to: target, velocity: velocity,
                        start: CACurrentMediaTime(), duration: duration, done: done)
        let link = window.displayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        motion = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let motion else { return }
        let time = max(0, link.targetTimestamp - motion.start)
        guard time < motion.duration else {
            stop()
            motion.window.setFrame(motion.to, display: true)
            return motion.done()
        }
        func value(_ from: CGFloat, _ to: CGFloat, _ velocity: CGFloat = 0) -> CGFloat {
            from + Self.spring.value(target: to - from, initialVelocity: velocity, time: time)
        }
        let origin = CGPoint(x: value(motion.from.minX, motion.to.minX, motion.velocity.dx),
                             y: value(motion.from.minY, motion.to.minY, motion.velocity.dy))
        if motion.from.size == motion.to.size {
            motion.window.setFrameOrigin(origin)
        } else {
            let size = CGSize(width: value(motion.from.width, motion.to.width),
                              height: value(motion.from.height, motion.to.height))
            motion.window.setFrame(NSRect(origin: origin, size: size), display: true)
        }
    }
}

/// The panel's content: the preview filling it, with glass buttons on hover.
private struct FloatingPreviewContent: View {
    @Environment(CameraPreview.self) private var preview
    let controller: FloatingPreview
    @State private var hovering = false

    var body: some View {
        LivePreview(gravity: .resizeAspectFill)
            // The buttons exist only while hovering.
            .accessibilityAction(named: "Mirror") { preview.mirrored.toggle() }
            .accessibilityAction(named: "Grid") { preview.showsGrid.toggle() }
            .accessibilityAction(named: "Close") { controller.hide() }
            .overlay {
                if hovering {
                    FloatingPreviewControls(preview: preview, close: controller.hide)
                        .transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: FloatingPreview.cornerRadius, style: .continuous))
            .onHover { inside in
                withAnimation(.easeOut(duration: 0.15)) { hovering = inside }
            }
            .onChange(of: preview.activeMode) { _, mode in
                controller.updateAspectRatio(mode)
            }
    }
}

/// Close at the top, mirror and grid at the bottom, as round glass buttons.
/// The accent marks one that's on.
struct FloatingPreviewControls: View {
    let preview: CameraPreview
    let close: () -> Void

    private static let gap: CGFloat = 8

    var body: some View {
        // Closer than the gap, so the buttons stay separate.
        GlassEffectContainer(spacing: Self.gap / 2) {
            VStack {
                HStack {
                    button("Close", systemImage: "xmark", help: "Close the floating preview", action: close)
                    Spacer()
                }
                Spacer()
                HStack(spacing: Self.gap) {
                    Spacer()
                    button("Mirror", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                           help: "Mirror the preview", isOn: preview.mirrored) { preview.mirrored.toggle() }
                    button("Grid", systemImage: "squareshape.split.3x3",
                           help: "Show a framing grid", isOn: preview.showsGrid) { preview.showsGrid.toggle() }
                }
            }
            .padding(10)
        }
    }

    /// `isOn` is `nil` for a button that isn't a switch.
    private func button(_ title: String, systemImage: String, help: String, isOn: Bool? = nil,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(width: 16, height: 16)
        }
        .buttonStyle(.glass(isOn == true ? .regular.tint(.accentColor) : .regular))
        .buttonBorderShape(.circle)
        .help(help)
        .accessibilityAddTraits(isOn == nil ? [] : isOn == true ? [.isToggle, .isSelected] : .isToggle)
    }
}
