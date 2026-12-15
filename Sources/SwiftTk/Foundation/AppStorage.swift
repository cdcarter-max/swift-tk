import Foundation

/// A value that's still there the next time the app runs.
///
/// Use it like ``State``:
///
/// ```swift
/// @AppStorage("playsSounds") var playsSounds = true
///
/// Checkbox("Play sounds", isOn: $playsSounds)
/// ```
///
/// The value can be anything `Codable`. It's kept in `UserDefaults`, so use it
/// for settings and not for documents or passwords.
///
/// Everything in the app that uses the same key sees the same value. Changes
/// made directly in `UserDefaults` don't update widgets.
@MainActor
@propertyWrapper
public final class AppStorage<Value: Codable> {
    private let key: String
    private let store: UserDefaults
    private let initialValue: Value
    private let observers: ObserverList

    /// Creates a stored value.
    ///
    /// - Parameters:
    ///   - wrappedValue: The value until something else is stored.
    ///   - key: The name to store it under.
    ///   - store: Where to keep it.
    public init(wrappedValue: Value, _ key: String, store: UserDefaults = .standard) {
        self.key = key
        self.store = store
        initialValue = wrappedValue
        observers = StorageObservers.list(for: key, in: store)
    }

    /// The current value. If what's stored has another type, this is the
    /// initial value.
    public var wrappedValue: Value {
        get {
            observers.track()
            return read() ?? initialValue
        }
        set {
            let changed = !isKnownEqual(read() ?? initialValue, newValue)
            write(newValue)
            if changed { observers.notify() }
        }
    }

    /// A binding to the value, written as `$playsSounds`.
    public var projectedValue: Binding<Value> {
        Binding(get: { self.wrappedValue }, set: { self.wrappedValue = $0 })
    }

    // Simple values are stored as they are, so that other tools can read them.
    // The rest is stored as JSON.

    private static var isSimple: Bool {
        // Putting these in an array crashes Swift 6.2 on Linux.
        Value.self == Bool.self || Value.self == Int.self || Value.self == Double.self
            || Value.self == String.self || Value.self == Data.self
    }

    private func read() -> Value? {
        if Self.isSimple { return store.object(forKey: key) as? Value }
        return store.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func write(_ value: Value) {
        if Self.isSimple { return store.set(value, forKey: key) }
        do {
            store.set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            Diagnostics.report("“\(key)” could not be stored: \(error)")
        }
    }
}

/// The observers of each stored value. Every `AppStorage` with the same key
/// shares them.
@MainActor
private enum StorageObservers {
    private struct Key: Hashable {
        let store: ObjectIdentifier
        let name: String
    }

    private static var lists: [Key: ObserverList] = [:]

    static func list(for name: String, in store: UserDefaults) -> ObserverList {
        let key = Key(store: ObjectIdentifier(store), name: name)
        if let list = lists[key] { return list }
        let list = ObserverList()
        lists[key] = list
        return list
    }
}
