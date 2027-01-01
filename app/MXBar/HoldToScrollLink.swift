/// Hold-to-scroll is one setting in two places: a switch under Scrolling in
/// the mouse's settings, and the Back or Forward button's action on the map.
/// Each place is read by its own model, so a change saved through one has to
/// be read again by the other.
///
/// Only a change asks for a read, and a read asks for nothing, so the two
/// can't set each other off. A change that failed asks too: it may have been
/// saved before it failed, which is why each model reads itself again then.
/// A mouse without the setting (the MX Master 4, whose thumb wheel scrolls
/// sideways) is never read twice for it.
///
/// Whether a mouse has the setting isn't known until its settings have been
/// read once. That read takes the saved settings first and then waits for the
/// mouse, so a button changed meanwhile is missing from its answer: it's owed
/// another, which it gets once the answer shows the mouse has the setting.
struct HoldToScrollLink {
    /// A button changed before the mouse's settings were first read.
    private var owesRead = false

    /// A button was changed. `panel` is the mouse's settings, if they've been
    /// read. Returns whether to read them again now.
    mutating func buttonChanged(panel: PointerPanel?, isReading: Bool) -> Bool {
        guard let panel else {
            // With no read out, the next one will have the change in it.
            owesRead = isReading
            return false
        }
        return Self.rereadsSettings(isWrite: true, hasHoldToScroll: panel.wheelHold != nil)
    }

    /// A call on the mouse's settings answered, with `panel` unless it failed.
    /// Returns whether to read them again now.
    mutating func settingsAnswered(panel: PointerPanel?, isReading: Bool) -> Bool {
        guard owesRead else { return false }
        // After a failure, what's still out may have begun before the change.
        guard let panel else {
            owesRead = isReading
            return false
        }
        owesRead = false
        return panel.wheelHold != nil
    }

    /// Has a mouse's settings and its button map read again after a change
    /// made through the other.
    @MainActor static func connect(_ pointer: PointerModel, _ buttons: ButtonsModel) {
        pointer.onButtonsChanged = { [weak buttons] in buttons?.refresh() }
        buttons.onChanged = { [weak pointer] in pointer?.buttonsChanged() }
    }

    /// A call on the mouse's settings finished: whether its buttons should be
    /// read again. `changesButtons` for the hold-to-scroll switch, the one
    /// setting that is also a button's action.
    static func rereadsButtons(isWrite: Bool, changesButtons: Bool) -> Bool {
        isWrite && changesButtons
    }

    /// A call on the mouse's buttons finished: whether its settings should be
    /// read again. Any change might be to the button that held the scroll,
    /// on a mouse that has the setting.
    static func rereadsSettings(isWrite: Bool, hasHoldToScroll: Bool) -> Bool {
        isWrite && hasHoldToScroll
    }
}
