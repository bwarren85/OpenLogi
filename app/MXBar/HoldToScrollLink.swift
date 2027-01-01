/// Hold-to-scroll is one setting in two places: a switch under Scrolling in
/// the mouse's settings, and the Back or Forward button's action on the map.
/// Each place is read by its own model, so a change saved through one has to
/// be read again by the other.
///
/// Only a saved change asks for a read, and a read asks for nothing, so the
/// two can't set each other off. A mouse without the setting (the MX Master
/// 4, whose thumb wheel scrolls sideways) is never read twice for it.
enum HoldToScrollLink {
    /// A call on the mouse's settings finished: whether its buttons should be
    /// read again. `changesButtons` for the hold-to-scroll switch, the one
    /// setting that is also a button's action.
    static func rereadsButtons(isWrite: Bool, changesButtons: Bool, succeeded: Bool) -> Bool {
        isWrite && changesButtons && succeeded
    }

    /// A call on the mouse's buttons finished: whether its settings should be
    /// read again. Any saved change might be to the button that held the
    /// scroll, on a mouse that has the setting.
    static func rereadsSettings(isWrite: Bool, succeeded: Bool, hasHoldToScroll: Bool) -> Bool {
        isWrite && succeeded && hasHoldToScroll
    }
}
