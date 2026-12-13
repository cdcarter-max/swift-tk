/// Scrolls widgets that don't fit, up and down.
///
/// ```swift
/// ScrollView(alignment: .leading) {
///     for message in messages { Label(message) }
/// }
/// ```
///
/// All the widgets are created up front, so use a ``Table`` for thousands of
/// rows. ``TextEditor`` and ``Table`` scroll without a scroll view.
@MainActor
public final class ScrollView: Widget {
    override class var command: String { "canvas" }

    private let content: VStack

    /// Creates a scroll view.
    ///
    /// - Parameters:
    ///   - height: The preferred height, in pixels.
    ///   - alignment: How to align widgets narrower than the view.
    ///   - spacing: The space between widgets, in pixels.
    ///   - content: The widgets, from top to bottom.
    public init(
        height: Int = 240, alignment: HorizontalAlignment = .center, spacing: Int = 8,
        @ListBuilder<Widget> content: @escaping @MainActor () -> [Widget]
    ) {
        self.content = VStack(alignment: alignment, spacing: spacing, content: content)
        super.init()
        self.content.parent = self
        setOption("-height", height)
        setOption("-highlightthickness", 0)
        setOption("-background", Color.windowBackground)
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { .both }

    override func createWindow(at path: String) -> String {
        let canvas = path + ".core"
        let bar = path + ".vertical"
        tk.run("ttk::frame", path)
        createCore(at: canvas)
        tk.run("ttk::scrollbar", bar, "-command", [canvas, "yview"])
        tk.run(canvas, "configure", "-yscrollcommand", [bar, "set"])
        tk.run("pack", bar, "-side", "right", "-fill", "y")
        tk.run("pack", canvas, "-side", "left", "-fill", "both", "-expand", true)
        return canvas
    }

    override func didRealize() {
        super.didRealize()
        guard let corePath else { return }
        content.realize(under: corePath)
        guard let contentPath = content.path else { return }
        let item = tk.run(corePath, "create", "window", 0, 0, "-anchor", "nw", "-window", contentPath).string

        // The content is as wide as the view, and the view at least as wide as the content.
        let fit: RawEventHandler = { [weak self] _ in
            guard let self, let canvas = self.corePath else { return false }
            let wanted = self.tk.run("winfo", "reqwidth", contentPath).int
            let height = self.tk.run("winfo", "reqheight", contentPath).int
            let width = max(wanted, Int(self.size.width))
            self.tk.run(canvas, "itemconfigure", item, "-width", width)
            self.tk.run(canvas, "configure", "-width", wanted, "-scrollregion", [0, 0, width, height])
            return false
        }
        tk.run("bind", corePath, "<Configure>", RawEvent.script(for: fit, in: callbacks))
        tk.run("bind", contentPath, "<Configure>", RawEvent.script(for: fit, in: callbacks))
        WheelScrolling.add(self)
    }

    override func tearDown() {
        content.tearDown()
        super.tearDown()
    }

    override func setEffectsPaused(_ isPaused: Bool) {
        super.setEffectsPaused(isPaused)
        content.setEffectsPaused(isPaused)
    }

    override func updateEnabled() { content.updateEnabled() }

    fileprivate func scroll(by pixels: Double) {
        guard let corePath else { return }
        let region = tk.run(corePath, "cget", "-scrollregion").list
        guard region.count == 4, let height = Double(region[3]), height > size.height else { return }
        let top = tk.run(corePath, "yview").doubles.first ?? 0
        tk.run(corePath, "yview", "moveto", top - pixels / height)
    }
}

/// Sends the mouse wheel to the scroll view under the pointer.
///
/// Tk sends it to the innermost widget instead, which is usually something
/// inside the scroll view.
@MainActor
private enum WheelScrolling {
    private struct Entry { weak var view: ScrollView? }

    private static var views: [Entry] = []
    private static var callbacks: CallbackBag?
    private static let classesThatScroll: Set = ["Text", "Treeview", "TCombobox", "TSpinbox"]

    static func add(_ view: ScrollView) {
        views.removeAll { $0.view == nil || $0.view === view }
        views.append(Entry(view: view))
        guard callbacks == nil else { return }
        let callbacks = CallbackBag()
        self.callbacks = callbacks
        for sequence in RawEvent.scrollSequences {
            Runtime.shared.interpreter.run(
                "bind", "all", sequence, "+" + RawEvent.script(for: handle, in: callbacks))
        }
    }

    private static func handle(_ event: RawEvent) -> Bool {
        let innermost = views.compactMap(\.view)
            .filter { view in view.path.map { event.window.hasPrefix($0 + ".") } ?? false }
            .max { $0.path!.count < $1.path!.count }
        guard let innermost, let scroll = event.scrollEvent else { return false }
        let windowClass = Runtime.shared.interpreter.run("winfo", "class", event.window).string
        if !classesThatScroll.contains(windowClass) { innermost.scroll(by: scroll.deltaY) }
        return false
    }
}
