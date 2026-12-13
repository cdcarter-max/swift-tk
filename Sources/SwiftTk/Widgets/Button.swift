/// A button that runs an action.
///
/// ```swift
/// Button("Send") { send(message) }
///     .defaultAction()
///     .disabled(message.isEmpty)
/// ```
@MainActor
public final class Button: Widget {
    /// The look of a button.
    public enum Style: Sendable {
        /// The usual look.
        case automatic
        /// A compact look for toolbars and rows. On Linux, the border appears
        /// only under the pointer.
        case toolbar
    }

    override class var command: String { "ttk::button" }

    /// What the button does.
    public var action: @MainActor () -> Void

    /// The text on the button.
    public var title: String {
        get { option("-text", default: "") }
        set { setOption("-text", newValue) }
    }

    /// An image to show next to the title.
    public var image: Image? {
        get { option("-image", default: ImageOption(image: nil)).image }
        set {
            setOption("-image", ImageOption(image: newValue))
            setOption("-compound", "left")
        }
    }

    /// Whether pressing Return clicks the button.
    ///
    /// The window highlights its default button. Return still works as usual
    /// in a ``TextEditor`` or ``Table``.
    public var isDefault = false {
        didSet { if isDefault != oldValue { defaultDidChange() } }
    }

    /// Creates a button.
    ///
    /// - Parameters:
    ///   - title: The text on the button. Updates when its state changes.
    ///   - image: An image to show next to the title.
    ///   - style: The look of the button.
    ///   - action: What the button does.
    public init(
        _ title: @autoclosure @escaping @MainActor () -> String,
        image: Image? = nil, style: Style = .automatic,
        action: @escaping @MainActor () -> Void
    ) {
        self.action = action
        super.init()
        if let image { self.image = image }
        if style == .toolbar { setOption("-style", "Toolbutton") }
        follow { [weak self] in self?.title = title() }
    }

    /// Runs the button's action, unless the button is disabled.
    public func press() { if shouldBeEnabled { action() } }

    /// Makes this the button that Return clicks. See ``isDefault``.
    @discardableResult
    public func defaultAction() -> Self {
        isDefault = true
        return self
    }

    private func defaultDidChange() {
        if let window { window.setDefault(isDefault, self) }
        // A disabled button shouldn't invite the user to press it.
        setOption("-default", isDefault && shouldBeEnabled ? "active" : "normal")
    }

    override func creationOptions() -> [TkOption] {
        super.creationOptions() + [("-command", callbacks.command { [weak self] _ in self?.action() })]
    }

    override func updateEnabled() {
        super.updateEnabled()
        if isDefault { defaultDidChange() }
    }
}

/// A box to switch something on or off.
///
/// ```swift
/// @State var playsSounds = true
///
/// Checkbox("Play sounds", isOn: $playsSounds)
/// ```
@MainActor
public final class Checkbox: Widget {
    override class var command: String { "ttk::checkbutton" }

    private let value: Binding<Bool>

    /// The text next to the box.
    public var title: String {
        get { option("-text", default: "") }
        set { setOption("-text", newValue) }
    }

    /// Whether the box is checked.
    public var isOn: Bool {
        get { value.wrappedValue }
        set { value.wrappedValue = newValue }
    }

    /// Creates a checkbox. The title updates when its state changes.
    public init(_ title: @autoclosure @escaping @MainActor () -> String, isOn: Binding<Bool>) {
        value = isOn
        super.init()
        follow { [weak self] in self?.title = title() }
        linkValue("-variable", read: { isOn.wrappedValue ? "1" : "0" }, write: { isOn.wrappedValue = $0 == "1" })
    }
}

/// A single radio button. Buttons with the same `selection` work as a group.
///
/// ``RadioGroup`` is easier unless you need to place the buttons yourself.
@MainActor
public final class RadioButton: Widget {
    override class var command: String { "ttk::radiobutton" }

    /// The text next to the button.
    public var title: String {
        get { option("-text", default: "") }
        set { setOption("-text", newValue) }
    }

    /// Creates a button that sets `selection` to `value`. The title updates
    /// when its state changes.
    public init<Value: Equatable>(
        _ title: @autoclosure @escaping @MainActor () -> String,
        value: Value, selection: Binding<Value>
    ) {
        super.init()
        setOption("-value", "1")
        follow { [weak self] in self?.title = title() }
        linkValue(
            "-variable",
            read: { selection.wrappedValue == value ? "1" : "0" },
            write: { if $0 == "1" { selection.wrappedValue = value } }
        )
    }
}

/// Radio buttons for choosing one value.
///
/// ```swift
/// enum Speed: String, CaseIterable { case slow, normal, fast }
/// @State var speed = Speed.normal
///
/// RadioGroup(selection: $speed, options: Speed.allCases) { $0.rawValue.capitalized }
/// ```
///
/// For a long list of options, use a ``Picker``.
@MainActor
public final class RadioGroup: Stack {
    /// Creates a radio button for each option.
    ///
    /// - Parameters:
    ///   - selection: The chosen value.
    ///   - options: The values to choose from.
    ///   - axis: Whether the buttons go down or across.
    ///   - spacing: The space between buttons, in pixels.
    ///   - title: Returns the text for a value. Defaults to its description.
    public init<Value: Equatable>(
        selection: Binding<Value>, options: [Value],
        axis: Axis = .vertical, spacing: Int = 6,
        title: @escaping @MainActor (Value) -> String = { "\($0)" }
    ) {
        super.init(axis: axis, spacing: spacing, horizontal: .leading) {
            options.map { option in RadioButton(title(option), value: option, selection: selection) }
        }
    }
}
