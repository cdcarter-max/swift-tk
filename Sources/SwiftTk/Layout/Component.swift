/// A reusable piece of interface made from other widgets.
///
/// ```swift
/// struct LabeledField: Component {
///     let title: String
///     let text: Binding<String>
///
///     var body: Widget {
///         HStack {
///             Label(title)
///             TextField(text)
///         }
///     }
/// }
/// ```
///
/// Use it like any other widget:
///
/// ```swift
/// VStack {
///     LabeledField(title: "Name", text: $name)
///     LabeledField(title: "Email", text: $email)
/// }
/// ```
@MainActor
public protocol Component {
    /// The widgets that make up the component.
    var body: Widget { get }
}
