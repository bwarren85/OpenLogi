/// What the camera's page knows of the camera's settings, and which replies
/// may change it.
///
/// The Brio sits on a KVM, so it leaves and comes back many times a day, and
/// a call made to one connection can answer after the next has begun. Each
/// call carries the connection it was made on; a reply from an earlier one
/// changes nothing here.
struct CameraSettingsState {
    /// `nil` until the first read finishes, and while no Brio is connected.
    private(set) var panel: CameraPanel?
    /// The last failure, shown until the next change succeeds or is dismissed.
    private(set) var problem: String?
    private var calls = 0
    private var connection = 0
    /// The capture id of the camera the connection is to.
    private var camera: String?

    /// A read or write is in progress.
    var isWorking: Bool { calls > 0 }

    /// Which connection a call was made on, or a gesture or slider began on.
    struct Ticket: Hashable, Sendable {
        fileprivate let connection: Int
    }

    enum Reply {
        case panel(CameraPanel)
        case failed(String)
        /// It was for a connection that had ended, so it was never made.
        case dropped
    }

    init(panel: CameraPanel? = nil, isWorking: Bool = false) {
        self.panel = panel
        calls = isWorking ? 1 : 0
    }

    /// The connection as it is now.
    var ticket: Ticket { Ticket(connection: connection) }

    /// A call that answers with the panel is on its way.
    mutating func begin() -> Ticket {
        calls += 1
        return ticket
    }

    /// The agent reported the camera by its capture id, or that there's none.
    /// A different camera is a different connection, with or without a gap
    /// between them: moved to another port between two of the agent's scans,
    /// the Brio is reported under a new id and never as gone. Returns
    /// whether the connection changed.
    mutating func seen(_ camera: String?) -> Bool {
        guard camera != self.camera else { return false }
        self.camera = camera
        clear()
        return true
    }

    /// Forget what the camera reported, and whatever its calls still have
    /// to say.
    private mutating func clear() {
        connection += 1
        panel = nil
        problem = nil
    }

    mutating func dismissProblem() { problem = nil }

    /// A call begun with `ticket` answered. Returns the panel if it's the
    /// camera's as it is now, for whoever follows it.
    mutating func finish(_ ticket: Ticket, _ reply: Reply) -> CameraPanel? {
        calls = max(0, calls - 1)
        guard ticket == self.ticket else { return nil }
        switch reply {
        case .panel(let panel):
            self.panel = panel
            problem = nil
            return panel
        case .failed(let message):
            problem = message
            return nil
        case .dropped:
            return nil
        }
    }

    /// A call that answers with nothing worked.
    mutating func succeeded(_ ticket: Ticket) {
        guard ticket == self.ticket else { return }
        problem = nil
    }

    /// A call that answers with nothing failed.
    mutating func failed(_ ticket: Ticket, _ message: String) {
        guard ticket == self.ticket else { return }
        problem = message
    }
}

extension CameraPanel {
    /// `control`'s state, if the camera has it and its range leaves anything
    /// to adjust.
    func adjustable(_ control: Control) -> ControlInfo? {
        controls.first { $0.control == control && $0.max > $0.min }
    }

    /// The picture is cropped, so pan and tilt have somewhere to move it.
    var isZoomed: Bool {
        guard let zoom = adjustable(.zoom) else { return false }
        return zoom.current > zoom.min
    }
}
