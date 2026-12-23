/// Something the main window's banner has to say.
struct WindowNotice: Equatable, Identifiable {
    enum Kind: Equatable { case agentNotRunning, agentSetup, permission, loginApproval, refusedChange, asleep }

    let kind: Kind
    let title: String
    let message: String?
    /// Which of its kind it is, which tells two alike refused changes apart.
    /// Not its place in the list: a notice stays the same one when an earlier
    /// notice clears.
    private let position: Int

    var id: String { "\(kind)-\(position)" }

    /// A sleeping mouse is only its state; everything else wants fixing.
    var isProblem: Bool { kind != .asleep }

    /// App-wide problems first, then the open device's, in the spec's order.
    static func list(agentRecovery: (title: String, message: String)?,
                     agentSetupProblem: String?,
                     permission: PermissionNotice?,
                     needsLoginApproval: Bool,
                     refusedChanges: [String],
                     mouseIsAsleep: Bool) -> [WindowNotice] {
        var notices: [WindowNotice] = []
        func add(_ kind: Kind, _ title: String, _ message: String? = nil) {
            notices.append(WindowNotice(kind: kind, title: title, message: message,
                                        position: notices.count { $0.kind == kind }))
        }

        if let agentRecovery {
            add(.agentNotRunning, agentRecovery.title, agentRecovery.message)
        }
        if let agentSetupProblem {
            add(.agentSetup, "Emmex Agent couldn't be set up", agentSetupProblem)
        }
        if let permission {
            add(.permission, permission.title, permission.message)
        }
        if needsLoginApproval {
            add(.loginApproval, "Emmex needs to be allowed in Login Items",
                "Until then the mice keep their default buttons after you log in.")
        }
        for change in refusedChanges {
            add(.refusedChange, change)
        }
        if mouseIsAsleep {
            add(.asleep, "Asleep or out of range",
                "Move the mouse to wake it. Until then, settings stored on the mouse can't change.")
        }
        return notices
    }
}
