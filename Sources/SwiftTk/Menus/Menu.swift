/// Something in a menu, such as a ``MenuItem`` or ``MenuToggle``.
///
/// Use menu elements in ``Window/menuBar(content:)``, ``MenuButton``, and
/// ``Modifiable/contextMenu(content:)``.
@MainActor
public class MenuElement {
    init() {}

    /// Adds the element to a Tk menu.
    func add(to path: String, host: MenuHost) {}
}

/// A menu item that performs an action.
///
/// ```swift
/// MenuItem("Save", shortcut: .primary("s"), isEnabled: hasChanges) { save() }
/// ```
@MainActor
public final class MenuItem: MenuElement {
    private let title: String
    private let shortcut: KeyShortcut?
    private let isEnabled: Bool
    private let action: @MainActor () -> Void

    /// Creates a menu item.
    ///
    /// - Parameters:
    ///   - title: The text of the item.
    ///   - shortcut: A keyboard shortcut. This works only in the menu bar.
    ///   - isEnabled: Whether the user can choose the item.
    ///   - action: What the item does.
    public init(
        _ title: String, shortcut: KeyShortcut? = nil, isEnabled: Bool = true,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.shortcut = shortcut
        self.isEnabled = isEnabled
        self.action = action
    }

    override func add(to path: String, host: MenuHost) {
        let action = action
        host.tk.run(
            path, "add", "command", "-label", title, "-accelerator", shortcut?.label ?? "",
            "-state", isEnabled ? "normal" : "disabled",
            "-command", host.callbacks.command { _ in action() })
        if let shortcut, isEnabled { host.bind(shortcut, to: action) }
    }
}

/// A menu item with a checkmark, for switching something on or off.
@MainActor
public final class MenuToggle: MenuElement {
    private let title: String
    private let shortcut: KeyShortcut?
    private let isOn: Binding<Bool>

    /// Creates a toggle.
    ///
    /// - Parameters:
    ///   - title: The text of the item.
    ///   - shortcut: A keyboard shortcut. This works only in the menu bar.
    ///   - isOn: The value to switch.
    public init(_ title: String, shortcut: KeyShortcut? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.shortcut = shortcut
        self.isOn = isOn
    }

    override func add(to path: String, host: MenuHost) {
        let isOn = isOn
        host.addChoice(
            "checkbutton", title: title, isChosen: isOn.wrappedValue, shortcut: shortcut, to: path
        ) { isOn.wrappedValue.toggle() }
    }
}

/// Menu items for choosing one value. The chosen one has a checkmark.
@MainActor
public final class MenuPicker: MenuElement {
    private struct Choice {
        let title: String
        let isChosen: Bool
        let choose: @MainActor () -> Void
    }

    private let choices: [Choice]

    /// Creates a menu item for each option.
    ///
    /// - Parameters:
    ///   - selection: The chosen value.
    ///   - options: The values to choose from.
    ///   - title: Returns the text for a value. Defaults to its description.
    public init<Value: Equatable>(
        selection: Binding<Value>, options: [Value],
        title: @MainActor (Value) -> String = { "\($0)" }
    ) {
        let current = selection.wrappedValue
        choices = options.map { option in
            Choice(title: title(option), isChosen: option == current) { selection.wrappedValue = option }
        }
    }

    override func add(to path: String, host: MenuHost) {
        for choice in choices {
            host.addChoice(
                "radiobutton", title: choice.title, isChosen: choice.isChosen, shortcut: nil,
                to: path, action: choice.choose)
        }
    }
}

/// A line between menu items.
@MainActor
public final class MenuDivider: MenuElement {
    /// Creates a menu divider.
    public override init() { super.init() }

    override func add(to path: String, host: MenuHost) { host.tk.run(path, "add", "separator") }
}

/// A menu in the menu bar, or a submenu.
@MainActor
public final class Menu: MenuElement {
    private let title: String
    private let elements: [MenuElement]

    /// Creates a menu with a title and items.
    public init(_ title: String, @ListBuilder<MenuElement> content: () -> [MenuElement]) {
        self.title = title
        elements = content()
    }

    override func add(to path: String, host: MenuHost) {
        let submenu = host.makeSubmenu(of: path)
        for element in elements { element.add(to: submenu, host: host) }
        host.tk.run(path, "add", "cascade", "-label", title, "-menu", submenu)
    }
}
