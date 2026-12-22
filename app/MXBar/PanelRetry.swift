/// Decides when a mouse report should read the mouse's button mappings again.
struct PanelRetry {
    private var hadIdentity = false

    /// Feed every report of the mouse; `false` for a mouse that's gone. A
    /// mouse that just woke and identified itself is read again whatever is
    /// showing or in flight, as that may be its receiver slot's mappings. A
    /// read that left no panel is retried once none is running.
    mutating func shouldRead(hasIdentity: Bool, hasPanel: Bool, isReading: Bool) -> Bool {
        let gained = hasIdentity && !hadIdentity
        hadIdentity = hasIdentity
        return gained || (hasIdentity && !hasPanel && !isReading)
    }
}
