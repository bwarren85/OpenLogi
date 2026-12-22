import AppKit
import SwiftUI

/// Waits for one key with modifiers and hands it on as "Shift+Cmd+K", showing
/// the keys as they're held. A key MXBar can't send keeps it open with a
/// reason. Escape cancels.
struct ActionShortcutRecorder: View {
    let cancel: () -> Void
    /// Whether the shortcut was taken; false keeps the recorder open.
    let accept: (String) -> Bool

    @State private var monitor: Any?
    @State private var held = ""
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 10) {
            Text("Press the shortcut").font(.headline)
            Text(held.isEmpty ? " " : held)
                .font(.title2.weight(.medium))
                .frame(minWidth: 140, minHeight: 30)
                .padding(.horizontal, 12)
                .background(.fill.quaternary, in: .rect(cornerRadius: 8, style: .continuous))
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .symbolRenderingMode(.multicolor)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Esc cancels").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(width: 260)
        .onAppear {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
                handle(event)
                return nil
            }
        }
        .onDisappear {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    /// The modifiers in the order macOS menus write them, with their glyph
    /// and the name the agent's shortcut parser reads.
    private static let modifiers: [(flag: NSEvent.ModifierFlags, glyph: String, name: String)] = [
        (.control, "⌃", "Ctrl"), (.option, "⌥", "Option"), (.shift, "⇧", "Shift"), (.command, "⌘", "Cmd"),
    ]

    private func handle(_ event: NSEvent) {
        if event.type == .flagsChanged {
            held = Self.glyphs(event.modifierFlags)
            return
        }
        if event.keyCode == 53 { return cancel() }
        // `charactersIgnoringModifiers` still applies Shift: ⇧4 would be "$".
        let unmodified = event.characters(byApplyingModifiers: [])
        guard let keys = Self.keys(keyCode: event.keyCode, unmodified: unmodified, flags: event.modifierFlags) else {
            problem = "MXBar can't send that key. Use a letter, number, arrow, F1–F12, Space, Tab or Return."
            return
        }
        held = Self.glyphs(event.modifierFlags) + Self.key(keyCode: event.keyCode, unmodified: unmodified).uppercased()
        if !accept(keys) { problem = "MXBar can't send \(held)." }
    }

    /// Held modifiers the way macOS menus write them: ⌃⌥⇧⌘.
    private static func glyphs(_ flags: NSEvent.ModifierFlags) -> String {
        modifiers.filter { flags.contains($0.flag) }.map(\.glyph).joined()
    }

    private static let named: [UInt16: String] = [
        36: "Return", 48: "Tab", 49: "Space", 51: "Backspace", 117: "Delete",
        123: "Left", 124: "Right", 125: "Down", 126: "Up",
        115: "Home", 119: "End", 116: "PageUp", 121: "PageDown",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    /// The key's name as the agent's shortcut parser reads it, if it has one.
    private static func key(keyCode: UInt16, unmodified: String?) -> String {
        if let name = named[keyCode] { return name }
        guard let character = unmodified?.lowercased(), character.count == 1 else { return "" }
        return character
    }

    /// "Shift+Cmd+4" from a key code, the character the key types with no
    /// modifiers held, and the held modifiers; nil for a key with no name.
    static func keys(keyCode: UInt16, unmodified: String?, flags: NSEvent.ModifierFlags) -> String? {
        let key = key(keyCode: keyCode, unmodified: unmodified)
        guard !key.isEmpty else { return nil }
        let held = modifiers.filter { flags.contains($0.flag) }.map(\.name)
        return (held + [key]).joined(separator: "+")
    }
}
