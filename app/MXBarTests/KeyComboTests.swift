import AppKit
import Carbon.HIToolbox
import Testing

struct KeyComboTests {
    private func press(_ keyCode: Int, _ flags: NSEvent.ModifierFlags) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
            keyCode: UInt16(keyCode)))
    }

    @Test func modifiersAreListedInTheOrderMenusUse() {
        let all = KeyCombo(keyCode: UInt32(kVK_Space),
                           modifiers: UInt32(cmdKey | shiftKey | optionKey | controlKey))
        #expect(all.label == "⌃⌥⇧⌘Space")
    }

    @Test(arguments: [(kVK_F1, "F1"), (kVK_F5, "F5"), (kVK_F13, "F13"), (kVK_F20, "F20")])
    func functionKeysAreNamed(keyCode: Int, name: String) {
        #expect(KeyCombo(keyCode: UInt32(keyCode), modifiers: 0).label == name)
    }

    @Test func aShortcutNeedsMoreThanShift() throws {
        #expect(KeyCombo(event: try press(kVK_F5, [])) == nil)
        #expect(KeyCombo(event: try press(kVK_F5, .shift)) == nil)
        let combo = try #require(KeyCombo(event: try press(kVK_F5, [.command, .shift])))
        #expect(combo.label == "⇧⌘F5")
    }

    @Test func aSavedShortcutReadsBackTheSame() throws {
        let data = try JSONEncoder().encode(KeyCombo.defaultFloatingPreview)
        #expect(try JSONDecoder().decode(KeyCombo.self, from: data) == .defaultFloatingPreview)
    }
}
