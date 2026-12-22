/// A model's last failure. A failed change stays until the next change
/// succeeds or the user dismisses it; a failed read clears on any success.
struct ProblemState: Equatable {
    private(set) var message: String?
    /// `message` is from a failed change.
    private var fromWrite = false

    mutating func failed(_ message: String, isWrite: Bool) {
        // The read after a failed change mustn't hide why the change failed.
        if fromWrite, !isWrite { return }
        self.message = message
        fromWrite = isWrite
    }

    mutating func succeeded(isWrite: Bool) {
        if fromWrite, !isWrite { return }
        dismiss()
    }

    mutating func dismiss() {
        message = nil
        fromWrite = false
    }
}
