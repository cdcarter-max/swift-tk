/// An icon in the macOS menu bar or the Linux system tray.
///
/// ```swift
/// let tray = TrayIcon(icon, tooltip: "\(unread) unread messages") {
///     MenuItem("Check Now") { checkMail() }
///     MenuItem("Quit") { quit() }
/// }
/// tray.show()
/// ```
///
/// An app can show one icon at a time. It stays until you hide it or the app
/// quits, even if you don't keep the `TrayIcon`.
///
/// This needs Tk 9. See ``isAvailable``. On Linux, it also depends on the
/// desktop: some don't have a system tray.
@MainActor
public final class TrayIcon {
    /// Whether the installed Tk can show tray icons.
    public static var isAvailable: Bool { Runtime.shared.hasTkCommand("systray") }

    /// The image. About 18 pixels high is a good size.
    public var image: Image {
        didSet { update("-image", image) }
    }

    /// The text that appears when the pointer is over the icon.
    public var tooltip = "" {
        didSet { update("-text", tkTooltip) }
    }

    /// Whether the app keeps running after its last window closes. Off by
    /// default.
    ///
    /// If you turn this on, offer a way to quit, such as a menu item.
    public var keepsAppRunning = false

    /// Whether the icon is showing.
    public var isShown: Bool { Runtime.isStarted && Runtime.shared.trayIcon === self }

    private let clickAction: (@MainActor () -> Void)?
    private let menuContent: @MainActor () -> [MenuElement]
    private var menu: MenuHost?
    private var effects: [Effect] = []
    private let callbacks = CallbackBag()
    private var tk: Interpreter { Runtime.shared.interpreter }

    /// Creates an icon. It appears when you call ``show()``.
    ///
    /// - Parameters:
    ///   - image: The image. Updates when its state changes.
    ///   - tooltip: The text that appears when the pointer is over the icon.
    ///     Updates when its state changes.
    ///   - onClick: What a click does. By default, it opens the menu.
    ///     A right-click always opens the menu.
    ///   - menu: The items in the menu.
    public init(
        _ image: @autoclosure @escaping @MainActor () -> Image,
        tooltip: @autoclosure @escaping @MainActor () -> String = "",
        onClick: (@MainActor () -> Void)? = nil,
        @ListBuilder<MenuElement> menu: @escaping @MainActor () -> [MenuElement] = { [] }
    ) {
        self.image = Effect.untracked(image)
        clickAction = onClick
        menuContent = menu
        effects.append(Effect { [weak self] in
            let image = image()
            if let self, self.image !== image { self.image = image }
        })
        effects.append(Effect { [weak self] in self?.tooltip = tooltip() })
    }

    /// Shows the icon, in place of any other. Does nothing if
    /// ``isAvailable`` is false.
    public func show() {
        guard !isShown, Self.isAvailable else { return }
        Runtime.shared.setTrayIcon(self)
        tk.run(
            "tk", "systray", "create", "-image", image, "-text", tkTooltip,
            "-button1", callbacks.command { [weak self] _ in self?.click() },
            "-button3", callbacks.command { [weak self] _ in self?.openMenu() })
    }

    /// Removes the icon. You can show it again later.
    public func hide() { if isShown { Runtime.shared.setTrayIcon(nil) } }

    /// Removes the icon from the screen. Only `Runtime` calls this.
    func remove() {
        if tk.run("tk", "systray", "exists").bool { tk.run("tk", "systray", "destroy") }
        menu?.remove()
        menu = nil
        callbacks.removeAll()
    }

    private func update(_ option: String, _ value: any TclRepresentable) {
        if isShown { tk.run("tk", "systray", "configure", option, value) }
    }

    private func click() { if let clickAction { clickAction() } else { openMenu() } }

    private func openMenu() {
        guard let menu = makeMenu() else { return }
        menu.popUp(
            at: CGPoint(x: tk.run("winfo", "pointerx", ".").int, y: tk.run("winfo", "pointery", ".").int))
    }

    /// Builds the menu anew, or returns `nil` if it has no items.
    func makeMenu() -> MenuHost? {
        menu?.remove()
        menu = nil
        guard !Effect.untracked(menuContent).isEmpty else { return nil }
        let host = MenuHost(in: "", name: "traymenu", content: menuContent)
        menu = host
        return host
    }

    /// The tooltip, written so that Tk shows it as it is.
    ///
    /// On Linux, Tk puts the text in a script where `%` is special, and shows
    /// braces around text with ordinary spaces.
    private var tkTooltip: String {
        guard Runtime.shared.windowingSystem == .x11 else { return tooltip }
        return tooltip.replacingOccurrences(of: "%", with: "%%").replacingOccurrences(of: " ", with: "\u{A0}")
    }
}
