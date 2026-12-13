/// A repeating timer.
@MainActor
final class Ticker {
    private let interval: Int
    private let action: @MainActor () -> Void
    private let started = ContinuousClock.now
    private var command: TclValueList?

    init(interval: Duration, action: @escaping @MainActor () -> Void) {
        self.interval = max(1, interval.milliseconds)
        self.action = action
    }

    /// Starts the timer. It stops when `callbacks` is emptied.
    func start(with callbacks: CallbackBag) {
        command = callbacks.command { _ in
            // Schedule first: the action may remove the widget, and must not be
            // followed by a timer for a callback that no longer exists.
            self.scheduleNext()
            self.action()
        }
        scheduleNext()
    }

    private func scheduleNext() {
        guard let command else { return }
        // Aim for multiples of the interval so that small delays don't add up.
        let elapsed = (ContinuousClock.now - started).milliseconds
        Runtime.shared.interpreter.run("after", interval - elapsed % interval, command)
    }
}

extension Duration {
    var milliseconds: Int {
        Int(components.seconds) * 1000 + Int(components.attoseconds / 1_000_000_000_000_000)
    }
}
