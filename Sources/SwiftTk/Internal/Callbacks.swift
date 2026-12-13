/// The Swift closures Tk can call, by number.
@MainActor
final class CallbackRegistry {
    /// Receives Tk's arguments. Returns `true` to stop anything else from
    /// handling the event.
    typealias Handler = @MainActor ([String]) -> Bool

    private var handlers: [Int: Handler] = [:]
    /// The last number given out. They're never reused, so a leftover timer
    /// calls nothing.
    private static var lastID = 0

    func add(_ handler: @escaping Handler) -> Int {
        Self.lastID += 1
        handlers[Self.lastID] = handler
        return Self.lastID
    }

    func remove(_ id: Int) { handlers[id] = nil }

    func call(_ id: Int, _ arguments: [String]) -> Bool {
        handlers[id]?(arguments) ?? false
    }
}

/// The callbacks of one widget or menu.
@MainActor
final class CallbackBag {
    private var ids: [Int] = []

    /// Registers a closure and returns the Tk command that calls it.
    func command(_ handler: @escaping @MainActor ([String]) -> Void) -> TclValueList {
        .init([callbackCommand, add { handler($0); return false }])
    }

    /// Registers a closure and returns its number.
    func add(_ handler: @escaping CallbackRegistry.Handler) -> Int {
        let id = Runtime.shared.callbacks.add(handler)
        ids.append(id)
        return id
    }

    func removeAll() {
        ids.forEach(Runtime.shared.callbacks.remove)
        ids = []
    }
}
