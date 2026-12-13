import Foundation

/// A window, with its widgets arranged from top to bottom.
///
/// Your app's first window comes from ``App/body``. Open others with
/// ``show()``:
///
/// ```swift
/// let window = Window("Preferences") {
///     Checkbox("Play sounds", isOn: $playsSounds)
/// }
/// window.show()
/// ```
@MainActor
public final class Window: Widget {
    override class var command: String { "toplevel" }

    private let content: VStack
    private let initialSize: CGSize?
    private var closeHandlers: [@MainActor () -> Void] = []
    private var closeCondition: @MainActor () -> Bool = { true }
    private var menuContent: (@MainActor () -> [MenuElement])?
    private var menuHost: MenuHost?
    private weak var defaultButton: Button?

    /// The text in the title bar.
    public var title = "" {
        didSet { if let path { tk.run("wm", "title", path, title) } }
    }

    /// Whether the user can resize the window.
    public var isResizable = true {
        didSet { if let path { tk.run("wm", "resizable", path, isResizable, isResizable) } }
    }

    /// The smallest size the user can make the window.
    public var minimumSize: CGSize? {
        didSet { applyMinimumSize() }
    }

    /// Whether the window fills the screen.
    public var isFullScreen = false {
        didSet { if let path { tk.run("wm", "attributes", path, "-fullscreen", isFullScreen) } }
    }

    /// Whether the window is open.
    public var isOpen: Bool { isRealized }

    /// Creates a window. It stays closed until you return it from
    /// ``App/body`` or call ``show()``.
    ///
    /// - Parameters:
    ///   - title: The text in the title bar. Updates when its state changes.
    ///   - width: The initial width, in pixels. Fits the content by default.
    ///   - height: The initial height, in pixels. Fits the content by
    ///     default.
    ///   - alignment: How to align widgets narrower than the window.
    ///   - spacing: The space between widgets, in pixels.
    ///   - padding: The space around the content, in pixels.
    ///   - content: The widgets in the window, from top to bottom.
    public init(
        _ title: @autoclosure @escaping @MainActor () -> String,
        width: Int? = nil, height: Int? = nil,
        alignment: HorizontalAlignment = .center, spacing: Int = 10, padding: Int = 16,
        @ListBuilder<Widget> content: @escaping @MainActor () -> [Widget]
    ) {
        self.content = VStack(alignment: alignment, spacing: spacing, content: content)
        initialSize = width == nil && height == nil ? nil : CGSize(width: width ?? 0, height: height ?? 0)
        super.init()
        addEventHandler(["<Return>"]) { [weak self] event in self?.handleReturn(event) ?? false }
        self.content.setOption("-padding", padding)
        self.content.parent = self
        follow { [weak self] in self?.title = title() }
    }

    // MARK: Opening and closing

    /// Opens the window, or brings it to the front if it's already open.
    public func show() {
        if let path {
            tk.run("wm", "deiconify", path)
            tk.run("raise", path)
            tk.run("focus", path)
            return
        }
        realize(under: "")
    }

    /// Opens the window and blocks `parent` until it closes.
    public func show(over parent: Window) {
        show()
        guard let path, let parentPath = parent.path else { return }
        tk.run("wm", "transient", path, parentPath)
        // A window can only take over input once it is visible.
        tk.run("tkwait", "visibility", path)
        guard isOpen else { return }
        tk.run("grab", "set", path)
        tk.run("focus", path)
    }

    /// Closes the window without checking ``shouldClose(_:)``. You can show
    /// it again later.
    public func close() {
        guard isOpen else { return }
        Runtime.shared.windowDidClose(self)
        detach()
        for handler in closeHandlers { handler() }
    }

    /// Closes the window if its ``shouldClose(_:)`` condition allows it.
    ///
    /// - Returns: `true` if the window closed; otherwise, `false`.
    @discardableResult
    func requestClose() -> Bool {
        guard closeCondition() else { return false }
        close()
        return true
    }

    /// Runs an action after the window closes.
    @discardableResult
    public func onClose(_ action: @escaping @MainActor () -> Void) -> Self {
        closeHandlers.append(action)
        return self
    }

    /// Decides whether the window may close when the user closes it or quits
    /// the app.
    ///
    /// Return `false` to keep the window open:
    ///
    /// ```swift
    /// Window("Editor") { TextEditor($text) }
    ///     .shouldClose { !hasChanges || Dialog.confirm("Discard your changes?") }
    /// ```
    @discardableResult
    public func shouldClose(_ condition: @escaping @MainActor () -> Bool) -> Self {
        closeCondition = condition
        return self
    }

    // MARK: Default button

    func setDefault(_ isDefault: Bool, _ button: Button) {
        if isDefault {
            defaultButton = button
        } else if defaultButton === button {
            defaultButton = nil
        }
    }

    /// Presses the default button, unless a text editor or table is using the
    /// Return key.
    private func handleReturn(_ event: RawEvent) -> Bool {
        let windowClass = tk.run("winfo", "class", event.window).string
        guard let button = defaultButton, button.isRealized, !["Text", "Treeview"].contains(windowClass)
        else { return false }
        button.press()
        return false
    }

    // MARK: Menu bar

    /// Adds a menu bar, which updates when its state changes.
    ///
    /// Menus appear at the top of the screen on macOS, and at the top of the
    /// window on Linux.
    ///
    /// ```swift
    /// Window("Notes") { TextEditor($text) }
    ///     .menuBar {
    ///         Menu("File") {
    ///             MenuItem("Save", shortcut: .primary("s"), isEnabled: hasChanges) { save() }
    ///         }
    ///     }
    /// ```
    @discardableResult
    public func menuBar(@ListBuilder<MenuElement> content: @escaping @MainActor () -> [MenuElement]) -> Self {
        menuContent = content
        installMenuBar()
        return self
    }

    /// An Edit menu to replace the developer menus that Tk shows on macOS by
    /// default.
    private var defaultMenuContent: (@MainActor () -> [MenuElement])? {
        guard Runtime.shared.windowingSystem == .aqua else { return nil }
        return { [EditCommand.menu() as MenuElement] }
    }

    private func installMenuBar() {
        guard let path, let menuContent = menuContent ?? defaultMenuContent else { return }
        menuHost?.remove()
        let host = MenuHost(in: path, name: "menubar", shortcutWindow: path, content: menuContent)
        tk.run(path, "configure", "-menu", host.path)
        menuHost = host
    }

    // MARK: Life cycle

    private func applyMinimumSize() {
        guard let path, let minimumSize else { return }
        tk.run("wm", "minsize", path, Int(minimumSize.width), Int(minimumSize.height))
    }

    override func didRealize() {
        super.didRealize()
        guard let path else { return }
        // Keep the window hidden until it is complete.
        tk.run("wm", "withdraw", path)
        tk.run("wm", "title", path, title)
        tk.run("wm", "resizable", path, isResizable, isResizable)
        tk.run(
            "wm", "protocol", path, "WM_DELETE_WINDOW",
            callbacks.command { [weak self] _ in self?.requestClose() })
        installMenuBar()
        content.realize(under: path)
        if let contentPath = content.path { tk.run("pack", contentPath, "-fill", "both", "-expand", true) }
        applyMinimumSize()
        if let initialSize {
            tk.run("update", "idletasks")
            let width = initialSize.width > 0 ? Int(initialSize.width) : tk.run("winfo", "reqwidth", path).int
            let height = initialSize.height > 0 ? Int(initialSize.height) : tk.run("winfo", "reqheight", path).int
            tk.run("wm", "geometry", path, "\(width)x\(height)")
        }
        if isFullScreen { tk.run("wm", "attributes", path, "-fullscreen", true) }
        tk.run("wm", "deiconify", path)
        tk.run("focus", path)
        Runtime.shared.windowDidOpen(self)
    }

    override func tearDown() {
        menuHost?.remove()
        menuHost = nil
        content.tearDown()
        super.tearDown()
    }

    override func setEffectsPaused(_ isPaused: Bool) {
        super.setEffectsPaused(isPaused)
        content.setEffectsPaused(isPaused)
    }

    override func updateEnabled() { content.updateEnabled() }
}
