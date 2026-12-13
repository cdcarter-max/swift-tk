import Foundation

/// A Tk menu, rebuilt whenever state it uses changes.
@MainActor
final class MenuHost {
    let path: String
    let callbacks = CallbackBag()
    var tk: Interpreter { Runtime.shared.interpreter }

    /// The window where keyboard shortcuts work, if any.
    private let shortcutWindow: String?
    private var boundSequences: [String] = []
    private var submenus: [String] = []
    private var variables: [String] = []
    private var submenuCounter = 0
    private var effect: Effect?

    /// Creates a menu inside the window at `parentPath`.
    init(
        in parentPath: String, name: String, shortcutWindow: String? = nil,
        content: @escaping @MainActor () -> [MenuElement]
    ) {
        path = "\(parentPath).\(name)"
        self.shortcutWindow = shortcutWindow
        tk.run("menu", path)
        effect = Effect { [weak self] in self?.render(content()) }
    }

    private func render(_ elements: [MenuElement]) {
        clear()
        for element in elements { element.add(to: path, host: self) }
    }

    private func clear() {
        tk.run(path, "delete", 0, "end")
        for submenu in submenus.reversed() { tk.run("destroy", submenu) }
        release()
    }

    /// Releases everything except the Tk menus.
    private func release() {
        if let shortcutWindow {
            for sequence in boundSequences { tk.run("bind", shortcutWindow, sequence, "") }
        }
        for variable in variables { tk.removeVariable(variable, id: 0) }
        callbacks.removeAll()
        submenus = []
        boundSequences = []
        variables = []
    }

    /// Destroys the menu.
    func remove() {
        effect?.pause()
        effect = nil
        release()
        tk.run("destroy", path)
    }

    /// Opens the menu at a point on the screen.
    func popUp(at point: CGPoint) { tk.run("tk_popup", path, Int(point.x), Int(point.y)) }

    // MARK: Used by menu elements

    func makeSubmenu(of parent: String) -> String {
        submenuCounter += 1
        let submenu = "\(parent).m\(submenuCounter)"
        tk.run("menu", submenu)
        submenus.append(submenu)
        return submenu
    }

    func bind(_ shortcut: KeyShortcut, to action: @escaping @MainActor () -> Void) {
        guard let shortcutWindow else { return }
        // Stop the event so that a text control doesn't also act on it.
        let script = RawEvent.script(for: { _ in action(); return true }, in: callbacks)
        tk.run("bind", shortcutWindow, shortcut.sequence, script)
        boundSequences.append(shortcut.sequence)
    }

    /// Adds a check or radio item.
    ///
    /// The menu is rebuilt when its state changes, so the Tk variable only
    /// affects how the item looks.
    func addChoice(
        _ kind: String, title: String, isChosen: Bool, shortcut: KeyShortcut?, to menu: String,
        action: @escaping @MainActor () -> Void
    ) {
        let variable = "\(path)#\(variables.count)"
        variables.append(variable)
        tk.setVariable(variable, isChosen ? "1" : "0")
        let onValueOption = kind == "radiobutton" ? "-value" : "-onvalue"
        tk.run(
            menu, "add", kind, "-label", title, "-variable", variable, onValueOption, "1",
            "-accelerator", shortcut?.label ?? "",
            "-command", callbacks.command { _ in action() })
        if let shortcut { bind(shortcut, to: action) }
    }
}

/// A button that opens a menu.
///
/// ```swift
/// MenuButton("Sort by") {
///     MenuPicker(selection: $order, options: Order.allCases)
/// }
/// ```
@MainActor
public final class MenuButton: Widget {
    override class var command: String { "ttk::menubutton" }

    private let content: @MainActor () -> [MenuElement]
    private var menu: MenuHost?

    /// The text on the button.
    public var title: String {
        get { option("-text", default: "") }
        set { setOption("-text", newValue) }
    }

    /// Creates a button that opens a menu. The title and the menu update when
    /// their state changes.
    public init(
        _ title: @autoclosure @escaping @MainActor () -> String,
        @ListBuilder<MenuElement> content: @escaping @MainActor () -> [MenuElement]
    ) {
        self.content = content
        super.init()
        follow { [weak self] in self?.title = title() }
    }

    override func didRealize() {
        super.didRealize()
        guard let corePath else { return }
        let menu = MenuHost(in: corePath, name: "menu", content: content)
        tk.run(corePath, "configure", "-menu", menu.path)
        self.menu = menu
    }

    override func tearDown() {
        menu?.remove()
        menu = nil
        super.tearDown()
    }
}

extension Modifiable where Self: Widget {
    /// Adds a menu that opens with a right-click.
    ///
    /// ```swift
    /// Label(file.name).contextMenu {
    ///     MenuItem("Delete") { delete(file) }
    /// }
    /// ```
    @discardableResult
    public func contextMenu(@ListBuilder<MenuElement> content: @escaping @MainActor () -> [MenuElement]) -> Self {
        // Built anew each time it opens, so it is always up to date.
        var openMenu: MenuHost?
        return on(.rightClick) { [weak self] mouse in
            guard let path = self?.corePath else { return }
            openMenu?.remove()
            let menu = MenuHost(in: path, name: "contextmenu", content: content)
            openMenu = menu
            menu.popUp(at: mouse.screenLocation)
        }
    }
}
