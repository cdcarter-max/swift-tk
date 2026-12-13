/// Lets you list widgets, menu items, or other elements in braces.
///
/// You can use `if`, `switch`, and `for`:
///
/// ```swift
/// VStack {
///     Label("Guests")
///     for guest in guests { Label(guest.name) }
///     if guests.isEmpty { Label("No guests") }
/// }
/// ```
///
/// Use it in your own functions, too. Put the element type in angle brackets:
///
/// ```swift
/// @MainActor
/// func card(@ListBuilder<Widget> content: @escaping @MainActor () -> [Widget]) -> Widget {
///     GroupBox("Card", content: content)
/// }
/// ```
@MainActor
@resultBuilder
public enum ListBuilder<Element> {
    /// Adds one element.
    public static func buildExpression(_ element: Element) -> [Element] { [element] }
    /// Adds an array of elements, such as the result of a function.
    public static func buildExpression(_ elements: [Element]) -> [Element] { elements }
    /// Combines everything in the braces.
    public static func buildBlock(_ parts: [Element]...) -> [Element] { parts.flatMap { $0 } }
    /// Supports `if` without `else`.
    public static func buildOptional(_ part: [Element]?) -> [Element] { part ?? [] }
    /// Supports `if`-`else` and `switch`.
    public static func buildEither(first: [Element]) -> [Element] { first }
    /// Supports `if`-`else` and `switch`.
    public static func buildEither(second: [Element]) -> [Element] { second }
    /// Supports `for`.
    public static func buildArray(_ parts: [[Element]]) -> [Element] { parts.flatMap { $0 } }
    /// Supports `if #available`.
    public static func buildLimitedAvailability(_ part: [Element]) -> [Element] { part }
}

extension ListBuilder where Element == Widget {
    /// Adds the body of a component.
    public static func buildExpression(_ component: some Component) -> [Widget] { [component.body] }
}
