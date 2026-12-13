/// A value that updates the interface when it changes.
///
/// Widgets that read the value update by themselves. Write `$` before the
/// name to pass a ``Binding`` to a control that edits it:
///
/// ```swift
/// @State var name = ""
///
/// TextField($name)
/// Label("Hello, \(name)!")
/// ```
///
/// Use `@State` in an ``App``, a ``Component``, or any `@MainActor` class. It
/// also works with local variables.
@MainActor
@propertyWrapper
public final class State<Value> {
    private var value: Value
    private let observers = ObserverList()

    /// Creates a state with an initial value. Write this as `@State var count
    /// = 0`.
    public init(wrappedValue: Value) { value = wrappedValue }

    /// The current value.
    ///
    /// Widgets update after the current event has been handled. Setting an
    /// equal value doesn't update anything.
    public var wrappedValue: Value {
        get {
            observers.track()
            return value
        }
        set {
            let changed = !isKnownEqual(value, newValue)
            value = newValue
            if changed { observers.notify() }
        }
    }

    /// A binding to the value, written as `$count`.
    public var projectedValue: Binding<Value> {
        Binding(get: { self.wrappedValue }, set: { self.wrappedValue = $0 })
    }
}

/// Whether two values are equal. Returns `false` if they can't be compared.
private func isKnownEqual<Value>(_ lhs: Value, _ rhs: Value) -> Bool {
    func compare<E: Equatable>(_ lhs: E) -> Bool { lhs == (rhs as? E) }
    guard let lhs = lhs as? any Equatable else { return false }
    return compare(lhs)
}
