import AppKit
import os
import SwiftUI

/// MXBar's menu bar icon. A click opens the panel, a right click or a
/// Control-click the menu.
///
/// It's AppKit's because SwiftUI's `MenuBarExtra` can't tell the clicks apart.
/// The panel copies the one `MenuBarExtra` makes: the same kind of window,
/// glass and place.
///
/// The panel's content exists only while the panel is open. `open()` puts it
/// in, and every way of closing ends in `close()`, which has the live preview
/// let go of the camera at once and takes the content out, after a short fade
/// if there is one.
@MainActor
final class StatusItem: NSObject {
    private static let log = Logger(subsystem: "com.bwarren85.mxbar", category: "Panel")
    private let mark: @MainActor @Sendable () -> MenuBarMark
    private let perform: (StatusMenuEntry) -> Void
    private var makeContent: (PanelPresence) -> NSView = { _ in NSView() }
    private var item: NSStatusItem?
    private lazy var panel = makePanel()
    private var isOpen = false
    /// The open panel's, or the one fading out.
    private var presence: PanelPresence?
    /// Clicks in other apps, watched while the panel is open.
    private var clickMonitor: Any?
    private var observations: [NSKeyValueObservation] = []
    private var following: Task<Void, Never>?
    /// What the icon shows, and for which menu bar.
    private var drawn: (mark: MenuBarMark, onDark: Bool)?
    /// When the panel or the menu last closed, in seconds since startup.
    private var closedAt: TimeInterval = 0
    /// The last mouse event acted on, by its time.
    private var handledEvent: TimeInterval?

    /// `mark` is what the icon shows, read again whenever something it read
    /// changes. `content` is given what to call when one of the menu's entries
    /// is chosen in the panel.
    init<Content: View>(mark: @escaping @MainActor @Sendable () -> MenuBarMark,
                        perform: @escaping (StatusMenuEntry) -> Void,
                        @ViewBuilder content: @escaping (@escaping (StatusMenuEntry) -> Void) -> Content) {
        self.mark = mark
        self.perform = perform
        super.init()
        makeContent = { [unowned self] presence in
            NSHostingView(rootView: PanelBackground(presence: presence, onResize: { [weak self] in self?.place($0) }) {
                content { [weak self] in self?.choose($0) }
            })
        }
    }

    /// Put the icon in the menu bar. Called once, when MXBar has launched.
    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.item = item
        // The name `MenuBarExtra` gave it, so it keeps its place.
        item.autosaveName = "Item-0"
        // Also as `MenuBarExtra` had it: dragging the icon out of the menu bar
        // quits MXBar, and it's back at the next launch. The switch in System
        // Settings is separate, and is macOS's to apply.
        item.behavior = [.removalAllowed, .terminationOnRemoval]
        item.isVisible = true
        if let button = item.button {
            draw(mark())
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        // macOS says when to open and close, so the panel takes its turn with
        // the menus and keyboard navigation of the menu bar. The action is
        // left with right clicks, and presses from VoiceOver.
        item.expandedInterfaceDelegate = self
        item.button?.sendAction(on: .rightMouseUp)
        closeWhenInterrupted(item)
        followState(item)
        #if DEBUG
        // With `MXBAR_PANEL` set, a Debug build opens the panel by itself, to
        // time it without a click.
        if ProcessInfo.processInfo.environment["MXBAR_PANEL"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.open() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self] in self?.close(animated: true) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 9) { [weak self] in self?.open() }
        }
        #endif
    }

    // MARK: Icon

    /// Draw the icon again when what it shows changes, or the menu bar turns
    /// light or dark over a new wallpaper.
    private func followState(_ item: NSStatusItem) {
        following = Task { [weak self, mark] in
            for await mark in Observations(mark) { self?.draw(mark) }
        }
        if let button = item.button {
            observations.append(button.observe(\.effectiveAppearance) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self, let drawn = self.drawn else { return }
                    self.draw(drawn.mark)
                }
            })
        }
    }

    private func draw(_ mark: MenuBarMark) {
        guard let button = item?.button else { return }
        let onDark = MenuBarIcon.isDark(button.effectiveAppearance)
        // Setting the image can report the appearance again.
        guard drawn?.mark != mark || drawn?.onDark != onDark else { return }
        drawn = (mark, onDark)
        button.image = MenuBarIcon.image(mark, onDark: onDark)
        button.setAccessibilityLabel(mark.label)
    }

    // MARK: Clicks

    @objc private func clicked() {
        // A press from the keyboard or VoiceOver has no event of its own, and
        // finds the last click's still current.
        let event = NSApplication.shared.currentEvent.flatMap { $0.timestamp == handledEvent ? nil : $0 }
        handledEvent = event?.timestamp ?? handledEvent
        if let event, event.window === item?.button?.window,
           StatusMenuEntry.isAsked(by: event.type, event.modifierFlags) {
            showMenu()
        } else if isOpen {
            close(animated: true)
        } else {
            open()
        }
    }

    /// Whether something closed so recently that the click being handled is
    /// the one that closed it.
    private var hasJustClosed: Bool {
        ProcessInfo.processInfo.systemUptime - closedAt < 0.3
    }

    // MARK: Menu

    private func showMenu() {
        close()
        guard let button = item?.button else { return }
        let menu = NSMenu()
        for entry in StatusMenuEntry.allCases {
            if entry.startsGroup { menu.addItem(.separator()) }
            let menuItem = NSMenuItem(title: entry.title, action: #selector(chose),
                                      keyEquivalent: entry.commandKey.map(String.init) ?? "")
            menuItem.target = self
            menuItem.representedObject = entry
            menu.addItem(menuItem)
        }
        button.highlight(true)
        // Returns when the menu has closed.
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + PanelPlacement.gap), in: button)
        button.highlight(false)
        closedAt = ProcessInfo.processInfo.systemUptime
    }

    @objc private func chose(_ sender: NSMenuItem) {
        guard let entry = sender.representedObject as? StatusMenuEntry else { return }
        choose(entry)
    }

    private func choose(_ entry: StatusMenuEntry) {
        close()
        perform(entry)
    }

    // MARK: Panel

    private func open() {
        guard !isOpen, !hasJustClosed, item?.button?.window != nil else { return }
        // The last one may still be fading out.
        takeDown()
        isOpen = true
        let presence = PanelPresence()
        self.presence = presence
        let clock = ContinuousClock(), began = clock.now
        let content = makeContent(presence)
        let built = clock.now
        // Sized and placed before the content goes in. The first panel after
        // launch would otherwise be laid out in a window with no size yet,
        // and slide from there to its place as it faded in.
        let fitting = content.fittingSize, room = 2 * PanelPlacement.shadowRoom
        place(CGSize(width: fitting.width - room, height: fitting.height - room))
        panel.contentView = content
        let placed = clock.now
        panel.ignoresMouseEvents = false
        let fades = PanelMotion.isOn
        panel.alphaValue = fades ? 0 : 1
        panel.makeKeyAndOrderFront(nil)
        Self.log.notice("Panel open: built \(String(describing: began.duration(to: built)), privacy: .public), sized \(String(describing: built.duration(to: placed)), privacy: .public), shown \(String(describing: placed.duration(to: clock.now)), privacy: .public)")
        // Something closed it on the way in.
        guard isOpen else { return takeDown() }
        if fades { fade(to: 1) {} }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.clickedElsewhere() }
        }
        // After the click, whose end takes the highlight off.
        DispatchQueue.main.async { [weak self] in
            guard let self, isOpen, !hasSession else { return }
            item?.button?.highlight(true)
        }
    }

    /// Close the panel, fading it out if `animated`. The camera is let go of
    /// now, not after the fade. Does nothing when it's closed.
    private func close(animated: Bool = false) {
        guard isOpen else { return }
        isOpen = false
        closedAt = ProcessInfo.processInfo.systemUptime
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        item?.button?.highlight(false)
        endSession()
        guard animated, PanelMotion.isOn, panel.isVisible, let presence else { return takeDown() }
        presence.isClosing = true
        panel.ignoresMouseEvents = true
        fade(to: 0) { [weak self] in
            // Unless it's been opened again since.
            if self?.presence === presence { self?.takeDown() }
        }
    }

    /// Hide the panel and take its content out.
    private func takeDown() {
        presence = nil
        panel.orderOut(nil)
        panel.contentView = nil
    }

    private func fade(to alpha: CGFloat, then done: @escaping @MainActor @Sendable () -> Void) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = PanelMotion.duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated(done)
        }
    }

    private func closeIfHidden() {
        if !panel.isVisible { close() }
    }

    /// Put the panel's glass under the icon at its content's size, in a
    /// window larger by the room for its shadow.
    private func place(_ size: CGSize) {
        guard isOpen, let icon = item?.button?.window,
              let screen = icon.screen ?? NSScreen.main else { return }
        let frame = PanelPlacement.frame(size: size, under: icon.frame, within: screen.visibleFrame)
        panel.setFrame(frame.insetBy(dx: -PanelPlacement.shadowRoom, dy: -PanelPlacement.shadowRoom), display: true)
        if frame.width > 0 { presence?.anchor.x = (icon.frame.midX - frame.minX) / frame.width }
    }

    private func clickedElsewhere() {
        // With a session, macOS says nothing of a click on the icon while the
        // panel is open, so this is the only word of it. Without one, the
        // button's action closes the panel when the click ends, and closing
        // it here as well would leave that click to open it again.
        if !hasSession, let icon = item?.button?.window?.frame, icon.contains(NSEvent.mouseLocation) { return }
        close(animated: true)
    }

    /// Close the panel for everything but a click: it was hidden or stopped
    /// being the key window, the icon went, or the screen changed under it.
    private func closeWhenInterrupted(_ item: NSStatusItem) {
        observations = [
            panel.observe(\.isVisible) { [weak self] _, _ in
                // Looked at afterwards: a panel being shown sends this too,
                // while it still says it's hidden.
                DispatchQueue.main.async { self?.closeIfHidden() }
            },
            item.observe(\.isVisible) { [weak self] _, _ in
                MainActor.assumeIsolated { if self?.item?.isVisible == false { self?.close() } }
            }
        ]
        let workspace = NSWorkspace.shared.notificationCenter
        // The first two are how a click somewhere else arrives.
        let interruptions: [(NotificationCenter, Notification.Name, Any?, fades: Bool)] = [
            (.default, NSWindow.didResignKeyNotification, panel, true),
            (.default, NSApplication.didResignActiveNotification, nil, true),
            (.default, NSApplication.didHideNotification, nil, false),
            (.default, NSApplication.didChangeScreenParametersNotification, nil, false),
            (workspace, NSWorkspace.activeSpaceDidChangeNotification, nil, false),
            (workspace, NSWorkspace.screensDidSleepNotification, nil, false),
            (workspace, NSWorkspace.sessionDidResignActiveNotification, nil, false)
        ]
        for (center, name, object, fades) in interruptions {
            center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close(animated: fades) }
            }
        }
    }

    private func makePanel() -> NSPanel {
        let panel = MenuBarPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: true)
        panel.title = "Emmex"
        panel.level = .popUpMenu
        // On the current desktop, over a full-screen app too.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The glass casts its own. The window's follows the window's square
        // frame, and showed as a dark outline with sharp corners.
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        // Hiding MXBar's windows (⌘H) mustn't stop the icon from working.
        panel.canHide = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.onCancel = { [weak self] in self?.close(animated: true) }
        return panel
    }
}

// MARK: Sessions

/// A "session" tracks the open panel, from the click that opens it to
/// whatever closes it.
extension StatusItem: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        if let click = NSApplication.shared.currentEvent {
            let wait = ProcessInfo.processInfo.systemUptime - click.timestamp
            Self.log.notice("Panel asked for \(wait, privacy: .public) s after event type \(click.type.rawValue, privacy: .public)")
        }
        if NSEvent.modifierFlags.contains(.control) {
            session.cancel()
            // Once macOS has finished with the session: the menu waits here
            // until it's closed.
            DispatchQueue.main.async { [weak self] in
                guard let self, !hasJustClosed else { return }
                showMenu()
            }
            return
        }
        open()
        if !isOpen { session.cancel() }
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        close(animated: animated)
    }
}

private extension StatusItem {
    var hasSession: Bool {
        item?.expandedInterfaceSession != nil
    }

    func endSession() {
        item?.expandedInterfaceSession?.cancel()
    }
}

/// A borderless panel that takes the keyboard without making MXBar the active
/// app, and closes on Escape.
private final class MenuBarPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }

    /// The window is larger than its glass, for the glass's shadow, and
    /// reaches over the menu bar icon. A click in that margin is a click
    /// outside the panel: it closes it, the icon's included.
    override func sendEvent(_ event: NSEvent) {
        let isPress = [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type)
        if isPress, let glass = contentView?.frame.insetBy(dx: PanelPlacement.shadowRoom, dy: PanelPlacement.shadowRoom),
           !glass.contains(event.locationInWindow) {
            onCancel?()
        } else {
            super.sendEvent(event)
        }
    }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

/// How the panel comes and goes: a fade, growing out of the icon.
private enum PanelMotion {
    static let duration: TimeInterval = 0.15
    /// The size it grows from and shrinks to.
    static let scale: CGFloat = 0.96

    @MainActor static var isOn: Bool { !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

/// One opening of the panel, for its content to follow.
@MainActor
@Observable
private final class PanelPresence {
    /// The panel is fading out.
    var isClosing = false
    /// The icon's middle, on the panel's top edge.
    @ObservationIgnored var anchor = UnitPoint.top
}

/// The glass behind the panel's content, in the shape of the system's own
/// menu bar panels. Reports its size whenever it changes.
private struct PanelBackground<Content: View>: View {
    let presence: PanelPresence
    let onResize: (CGSize) -> Void
    @ViewBuilder let content: Content
    @State private var hasAppeared = false

    var body: some View {
        let isFullSize = hasAppeared && !presence.isClosing
        content
            .environment(\.showsLivePreview, !presence.isClosing)
            .glassEffect(.regular, in: .rect(cornerRadius: 16, style: .continuous))
            .onGeometryChange(for: CGSize.self, of: \.size) { onResize($0) }
            .scaleEffect(isFullSize || !PanelMotion.isOn ? 1 : PanelMotion.scale, anchor: presence.anchor)
            .animation(.easeOut(duration: PanelMotion.duration), value: isFullSize)
            .onAppear { hasAppeared = true }
            .padding(PanelPlacement.shadowRoom)
            // While the window catches up with a new height, the top stays put.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
