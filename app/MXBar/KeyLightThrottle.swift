/// Thins out a slider drag: at most one report per kind of command each
/// interval, the latest value winning, and the last value always going out.
/// It keeps no timer; the driver asks what to do next.
struct KeyLightThrottle {
    enum Step: Equatable {
        case send(KeyLightCommand)
        /// Values are waiting, but none may go out for this long.
        case wait(Duration)
    }

    let interval: Duration
    private var waiting: [KeyLightCommand.Kind: KeyLightCommand] = [:]
    private var nextAllowed: [KeyLightCommand.Kind: ContinuousClock.Instant] = [:]

    init(interval: Duration) {
        self.interval = interval
    }

    /// The slider moved: this value replaces any still waiting.
    mutating func offer(_ command: KeyLightCommand) {
        waiting[command.kind] = command
    }

    /// Forget a value still waiting, because something newer replaces it.
    mutating func drop(_ kind: KeyLightCommand.Kind) {
        waiting[kind] = nil
    }

    /// What to do now; `nil` when nothing is waiting.
    mutating func next(at now: ContinuousClock.Instant) -> Step? {
        let due = waiting.keys.map { (kind: $0, at: nextAllowed[$0] ?? now) }
        guard let first = due.min(by: { $0.at < $1.at }) else { return nil }
        guard first.at <= now, let command = waiting.removeValue(forKey: first.kind) else {
            return .wait(now.duration(to: first.at))
        }
        nextAllowed[first.kind] = now + interval
        return .send(command)
    }
}

extension KeyLightCommand {
    enum Kind: Hashable {
        case brightness, temperature
    }

    var kind: Kind {
        switch self {
        case .brightness: .brightness
        case .temperature: .temperature
        }
    }
}
