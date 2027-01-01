/// Which profile's buttons a mouse's page shows, and which replies from the
/// agent may change that.
///
/// Calls go out in order on one queue and answer in that order, but the
/// profile shown can change while they're out. Each call carries the moment
/// it was made in: the profile shown moves that on, and so does the mouse
/// going away. Only an answer from the present moment is the profile's
/// buttons; one from before is at best an older copy, even when it's for the
/// same app.
struct ButtonsState {
    /// The app profile shown, by bundle id; `nil` for all apps.
    private(set) var app: String?
    /// The last buttons taken, whichever profile they were for: kept for the
    /// list of apps while another profile is read. Views use `shownPanel`.
    private(set) var panel: BindingsPanel?
    private(set) var problem = ProblemState()
    private var calls = 0
    private var moment = 0
    /// The moment `panel` answered a call from.
    private var panelMoment: Int?

    /// A read or write is in progress.
    var isWorking: Bool { calls > 0 }

    /// The buttons of the profile `app` names, once a call made since it was
    /// chosen has answered with them.
    var shownPanel: BindingsPanel? {
        panelMoment == moment ? panel?.showing(app) : nil
    }

    /// When a call was made, and whether it changes anything.
    struct Ticket: Equatable, Sendable {
        fileprivate let moment: Int
        let isWrite: Bool
    }

    enum Reply {
        case panel(BindingsPanel)
        case failed(String)
    }

    /// Show `app`'s profile. `false` if it's the one shown, with nothing to
    /// read again.
    mutating func show(app: String?) -> Bool {
        guard app != self.app else { return false }
        self.app = app
        moment += 1
        return true
    }

    /// The mouse went away: its buttons go with it, and so does whatever
    /// calls still out have to say about them.
    mutating func mouseGone() {
        panel = nil
        moment += 1
    }

    mutating func begin(isWrite: Bool) -> Ticket {
        calls += 1
        return Ticket(moment: moment, isWrite: isWrite)
    }

    /// A call answered. `true` when the buttons should be read again: a
    /// change failed and nothing else is on its way to say where things
    /// stand.
    mutating func finish(_ ticket: Ticket, _ reply: Reply) -> Bool {
        calls = max(0, calls - 1)
        let isCurrent = ticket.moment == moment
        // A change was saved, or wasn't, whatever is shown by now. A read
        // from before says nothing about the profile shown now.
        let counts = isCurrent || ticket.isWrite
        switch reply {
        case .panel(let panel):
            if counts { problem.succeeded(isWrite: ticket.isWrite) }
            guard isCurrent, panel.app == app else { return false }
            self.panel = panel
            panelMoment = moment
            return false
        case .failed(let message):
            if counts { problem.failed(message, isWrite: ticket.isWrite) }
            return ticket.isWrite && calls == 0
        }
    }

    /// Something asked for can't be done, before any call was made.
    mutating func refuse(_ message: String) {
        problem.failed(message, isWrite: true)
    }

    mutating func dismissProblem() { problem.dismiss() }
}
