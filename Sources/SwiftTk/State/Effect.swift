/// A closure that runs again when any state it read changes.
///
/// While an effect runs, it is `Effect.current`, and each state it reads adds
/// it as an observer. A changed state hands its observers to `Scheduler`,
/// which runs them after the current event.
@MainActor
final class Effect {
    private static var nextID = 0
    fileprivate static var current: Effect?

    let id: Int
    /// Counts runs, so that observer lists can ignore entries from earlier
    /// ones.
    fileprivate private(set) var generation = 0
    private(set) var isPaused = false
    private let body: @MainActor () -> Void

    /// Creates an effect and runs it.
    init(_ body: @escaping @MainActor () -> Void) {
        self.body = body
        Effect.nextID += 1
        id = Effect.nextID
        run()
    }

    func run() {
        guard !isPaused else { return }
        generation += 1
        let outer = Effect.current
        Effect.current = self
        defer { Effect.current = outer }
        body()
    }

    /// Stops the effect from running until `resume()`.
    func pause() {
        isPaused = true
        Scheduler.cancel(self)
    }

    /// Runs the effect, in case it missed a change, and lets it run again.
    func resume() {
        guard isPaused else { return }
        isPaused = false
        run()
    }

    /// Runs a closure without observing the state it reads.
    static func untracked<T>(_ body: @MainActor () -> T) -> T {
        let outer = current
        current = nil
        defer { current = outer }
        return body()
    }
}

/// The effects that observe a state.
@MainActor
final class ObserverList {
    private struct Entry {
        weak var effect: Effect?
        let generation: Int

        @MainActor var isCurrent: Bool { effect?.generation == generation }
    }

    private var entries: [Int: Entry] = [:]
    private var pruneThreshold = 32

    func track() {
        guard let effect = Effect.current else { return }
        entries[effect.id] = Entry(effect: effect, generation: effect.generation)
        if entries.count > pruneThreshold {
            entries = entries.filter { $0.value.isCurrent }
            pruneThreshold = max(32, entries.count * 2)
        }
    }

    func notify() {
        let observers = entries.values
        entries = [:]
        for entry in observers {
            if let effect = entry.effect, entry.isCurrent { Scheduler.schedule(effect) }
        }
    }
}

/// Effects waiting to run after the current event.
@MainActor
enum Scheduler {
    private static var pending: [Int: Effect] = [:]
    private static var isFlushing = false

    static func schedule(_ effect: Effect) {
        guard !effect.isPaused else {
            return  // It will catch up when it resumes.
        }
        pending[effect.id] = effect
        // The event loop flushes after every event. This covers the loops that Tk
        // runs by itself, such as while a dialog is open.
        if Runtime.isStarted { Runtime.shared.flushWhenIdle() }
    }

    static func cancel(_ effect: Effect) { pending[effect.id] = nil }

    static func flush() {
        guard !isFlushing else { return }
        isFlushing = true
        defer { isFlushing = false }

        var rounds = 0
        while !pending.isEmpty {
            // Containers are created before their children, so running in order of
            // creation removes outdated children before they can update.
            for id in pending.keys.sorted() {
                pending.removeValue(forKey: id)?.run()
            }
            rounds += 1
            if rounds == 100 {
                Diagnostics.report("State keeps changing in response to its own changes; giving up.")
                pending = [:]
            }
        }
    }
}
