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
///
/// Until a read asked for after the change has answered, the settings on show
/// are older than the button. If that read fails they stay so, and the next
/// report of the mouse asks again.
struct HoldToScrollLink {
    /// A button change the settings haven't caught up with.
    private struct Change {
        /// Calls that were out when it was made, whose answers may not have
        /// it in them.
        var older: Int
        /// The read it's owed has been asked for.
        var hasAsked: Bool
    }
    private var change: Change?

    /// The settings on show are from before a button was changed, and the
    /// read for it has been asked for.
    var isBehind: Bool { change?.hasAsked == true }

    /// A button was changed, with `calls` out on the mouse's settings.
    /// `panel` is those settings, if they've been read. Returns whether to
    /// read them again now.
    mutating func buttonChanged(panel: PointerPanel?, calls: Int) -> Bool {
        guard let panel else {
            // With no call out, the next read will have the change in it.
            change = calls > 0 ? Change(older: calls, hasAsked: false) : nil
            return false
        }
        guard Self.rereadsSettings(isWrite: true, hasHoldToScroll: panel.wheelHold != nil) else { return false }
        change = Change(older: calls, hasAsked: true)
        return true
    }

    /// A call on the mouse's settings answered, with `panel` unless it failed.
    /// Calls answer in the order they're made. Returns whether to read the
    /// settings again now.
    mutating func settingsAnswered(panel: PointerPanel?) -> Bool {
        guard var change else { return false }
        if let panel, panel.wheelHold == nil {
            self.change = nil
            return false
        }
        guard change.older > 0 else {
            // Asked for after the change. A failure leaves it owed.
            if panel != nil { self.change = nil }
            return false
        }
        change.older -= 1
        let asks = panel != nil && !change.hasAsked
        if asks { change.hasAsked = true }
        // Every older call failed: nothing is on show to be out of date.
        self.change = change.older == 0 && !change.hasAsked ? nil : change
        return asks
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
