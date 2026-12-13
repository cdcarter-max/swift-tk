/// A reference to a value stored somewhere else, for controls that edit it.
///
/// Write `$` before a ``State`` to get a binding. Keep going with dots to
/// reach a property inside it:
///
/// ```swift
/// struct Person { var name = "", isSubscribed = false }
///
/// @State var person = Person()
///
/// TextField($person.name)
/// Checkbox("Subscribed", isOn: $person.isSubscribed)
/// ```
///
/// In a ``Component``, use `@Binding` for a value the component edits but
/// doesn't own.
@MainActor
@dynamicMemberLookup
@propertyWrapper
public struct Binding<Value> {
    private let get: @MainActor () -> Value
    private let set: @MainActor (Value) -> Void

    /// Creates a binding that computes or converts its value.
    ///
    /// - Parameters:
    ///   - get: Returns the value.
    ///   - set: Stores a new value.
    public init(get: @escaping @MainActor () -> Value, set: @escaping @MainActor (Value) -> Void) {
        self.get = get
        self.set = set
    }

    /// The value. Setting it changes the original.
    public var wrappedValue: Value {
        get { get() }
        nonmutating set { set(newValue) }
    }

    /// The binding itself, so you can use `$` with a `@Binding` property.
    public var projectedValue: Binding<Value> { self }

    /// A binding to a property of the value.
    public subscript<Member>(dynamicMember keyPath: WritableKeyPath<Value, Member>) -> Binding<Member> {
        Binding<Member>(
            get: { wrappedValue[keyPath: keyPath] },
            set: { wrappedValue[keyPath: keyPath] = $0 }
        )
    }
}
