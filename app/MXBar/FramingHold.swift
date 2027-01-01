import CoreGraphics

/// The drag and the pinch on the camera's picture: where each began, what it
/// last sent, and which connection to the camera it's for.
///
/// The Brio can be replaced under a hand that's still moving: gone and back
/// on the KVM, or under a new id with no gap. A gesture belongs to the
/// connection it began on and does nothing to another, however long it's
/// held. One that was finished for it, as another tab was chosen, is over in
/// the same way: nothing more it says counts until the next one begins.
struct FramingHold {
    typealias Connection = CameraSettingsState.Ticket

    enum Gesture: CaseIterable { case drag, pinch }

    private struct Held {
        /// Where it began, which tells it from the next one: a gesture that's
        /// interrupted never says it ended.
        let origin: CGPoint
        let connection: Connection
        var isOver = false
        var start: [Control: Int32]?
        /// What it last sent each control, to save when it ends.
        var sent: [Control: Int32] = [:]
    }

    private var held: [Gesture: Held] = [:]

    /// The gesture that began at `origin` moved, with the camera on
    /// `connection`. `false` if it's not one to follow.
    mutating func moved(_ gesture: Gesture, from origin: CGPoint, on connection: Connection) -> Bool {
        if held[gesture]?.origin != origin {
            held[gesture] = Held(origin: origin, connection: connection)
        }
        guard let now = held[gesture] else { return false }
        return !now.isOver && now.connection == connection
    }

    /// The controls' values as it began to change them: `current`, the first
    /// time it's asked.
    mutating func start(_ gesture: Gesture, current: [Control: Int32]) -> [Control: Int32] {
        if held[gesture]?.start == nil { held[gesture]?.start = current }
        return held[gesture]?.start ?? current
    }

    mutating func sent(_ value: Int32, to control: Control, by gesture: Gesture) {
        held[gesture]?.sent[control] = value
    }

    /// It was let go: what to save, if the camera it was for is still there.
    mutating func ended(_ gesture: Gesture, on connection: Connection?) -> [Control: Int32] {
        defer { held[gesture] = nil }
        guard let now = held[gesture], now.connection == connection else { return [:] }
        return now.sent
    }

    /// Nothing will say they were let go: another tab was chosen, or the
    /// window closed. What to save, if the camera they were for is still
    /// there.
    mutating func finishAll(on connection: Connection?) -> [Control: Int32] {
        var values: [Control: Int32] = [:]
        for gesture in Gesture.allCases {
            guard let now = held[gesture] else { continue }
            if now.connection == connection { values.merge(now.sent) { $1 } }
            held[gesture]?.isOver = true
            held[gesture]?.sent = [:]
        }
        return values
    }

    /// The picture is being dragged, by a drag that's moving it.
    func isDragging(on connection: Connection?) -> Bool {
        guard let drag = held[.drag] else { return false }
        return !drag.isOver && drag.connection == connection && drag.start != nil
    }
}
