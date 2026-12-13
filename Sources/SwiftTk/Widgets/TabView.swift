/// Pages with tabs to switch between them.
///
/// ```swift
/// TabView {
///     Tab("General") { Checkbox("Open at login", isOn: $opensAtLogin) }
///     Tab("Advanced") { Slider($quality) }
/// }
/// ```
@MainActor
public final class TabView: Container {
    override class var command: String { "ttk::notebook" }

    private let selection: Binding<Int>

    /// Creates a tab view. Pass `selection` to read or change which tab is
    /// open, counting from zero.
    public init(selection: Binding<Int>? = nil, @ListBuilder<Tab> content: @escaping @MainActor () -> [Tab]) {
        let selection = selection ?? State(wrappedValue: 0).projectedValue
        self.selection = selection
        super.init(content: content)
        follow { [weak self] in
            let index = selection.wrappedValue
            self?.showTab(at: index)
        }
        addEventHandler(["<<NotebookTabChanged>>"]) { [weak self] _ in
            guard let self, let corePath = self.corePath else { return false }
            let current = self.tk.run(corePath, "index", "current")
            if let index = Int(current.string) { self.selection.wrappedValue = index }
            return false
        }
    }

    private func showTab(at index: Int) {
        guard let corePath, children.indices.contains(index) else { return }
        tk.run(corePath, "select", index)
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { .both }

    override func arrangeChildren() {
        guard let corePath else { return }
        for case let tab as Tab in children {
            guard let path = tab.path else { continue }
            tk.run(corePath, "insert", "end", path, "-text", tab.title, "-sticky", "nsew")
            tk.run(corePath, "tab", path, "-state", tab.isVisible ? "normal" : "hidden")
        }
        showTab(at: Effect.untracked { selection.wrappedValue })
    }
}

/// A page in a ``TabView``, with its widgets arranged from top to bottom.
@MainActor
public final class Tab: Stack {
    /// The text on the tab.
    public var title: String {
        didSet { if title != oldValue { (parent as? Container)?.layoutDidChange() } }
    }

    /// Creates a page.
    ///
    /// - Parameters:
    ///   - title: The text on the tab. Updates when its state changes.
    ///   - alignment: How to align widgets narrower than the page.
    ///   - spacing: The space between widgets, in pixels.
    ///   - padding: The space around the content, in pixels.
    ///   - content: The widgets, from top to bottom.
    public init(
        _ title: @autoclosure @escaping @MainActor () -> String,
        alignment: HorizontalAlignment = .leading, spacing: Int = 8, padding: Int = 12,
        @ListBuilder<Widget> content: @escaping @MainActor () -> [Widget]
    ) {
        self.title = ""
        super.init(axis: .vertical, spacing: spacing, horizontal: alignment, content: content)
        setOption("-padding", padding)
        follow { [weak self] in self?.title = title() }
    }
}


/// Widgets side by side, with dividers the user can drag.
///
/// ```swift
/// SplitView {
///     Table(folders, selection: $folder) { Column("Folder") { $0.name } }
///     TextEditor($text)
/// }
/// ```
///
/// Extra space goes to widgets that expand. See ``Modifiable/expand(_:)``.
@MainActor
public final class SplitView: Container {
    override class var command: String { "ttk::panedwindow" }

    private let axis: Axis

    /// Creates a split view. Pass `.vertical` to stack the widgets instead.
    public init(_ axis: Axis = .horizontal, @ListBuilder<Widget> content: @escaping @MainActor () -> [Widget]) {
        self.axis = axis
        super.init(content: content)
        setOption("-orient", axis.tkName)
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { .both }

    override func hideChild(at path: String) {
        guard let corePath, panes.contains(path) else { return }
        tk.run(corePath, "forget", path)
    }

    private var panes: [String] { corePath.map { tk.run($0, "panes").list } ?? [] }

    override func arrangeChildren() {
        guard let corePath else { return }
        for child in children {
            guard let path = child.path else { continue }
            guard child.isVisible else {
                hideChild(at: path)
                continue
            }
            let stretches = child.expansion(along: axis).contains(Axis.Set(axis))
            tk.run(corePath, "insert", "end", path, "-weight", stretches)
        }
    }
}
