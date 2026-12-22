import AppKit
import Testing

@MainActor
struct ShortcutKeysTests {
    @Test func shift_with_a_digit_keeps_the_digit() {
        #expect(ActionShortcutRecorder.keys(keyCode: 21, unmodified: "4", flags: [.command, .shift])
            == "Shift+Cmd+4")
    }

    @Test(arguments: ["\r", "x", nil])
    func named_keys_win(unmodified: String?) {
        #expect(ActionShortcutRecorder.keys(keyCode: 36, unmodified: unmodified, flags: .command)
            == "Cmd+Return")
    }

    @Test func a_key_with_no_character_is_refused() {
        #expect(ActionShortcutRecorder.keys(keyCode: 10, unmodified: nil, flags: .command) == nil)
    }
}
