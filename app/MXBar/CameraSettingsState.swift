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

    /// A read or write is in progress.
    var isWorking: Bool { calls > 0 }

    /// Which connection a call was made on.
    struct Ticket: Equatable, Sendable {
        fileprivate let connection: Int
    }

    enum Reply {
        case panel(CameraPanel)
        case failed(String)
    }

    init(panel: CameraPanel? = nil, isWorking: Bool = false) {
        self.panel = panel
        calls = isWorking ? 1 : 0
    }

    /// The connection as it is now, for a call whose reply is only its failure.
    var ticket: Ticket { Ticket(connection: connection) }

    /// A call that answers with the panel is on its way.
    mutating func begin() -> Ticket {
        calls += 1
        return ticket
    }

    /// The Brio went away: forget what it reported, and whatever its calls
    /// still have to say.
    mutating func clear() {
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
        }
    }

    /// A call that only reports its failure failed.
    mutating func failed(_ ticket: Ticket, _ message: String) {
        guard ticket == self.ticket else { return }
        problem = message
    }
}
