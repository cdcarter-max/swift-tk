import Foundation

/// An area for drawing shapes, text, and images.
///
/// Describe the drawing in braces, and it's redrawn when its state changes:
///
/// ```swift
/// Canvas(width: 200, height: 24) {
///     Rectangle(CGRect(x: 0, y: 0, width: 200 * level, height: 24), fill: .accent)
/// }
/// ```
///
/// Or add items yourself, and change them later:
///
/// ```swift
/// let canvas = Canvas(width: 300, height: 200)
/// let ball = canvas.add(Oval(center: CGPoint(x: 50, y: 50), radius: 20, fill: .red))
/// ball.on(.click) { _ in ball.fill = .blue }
/// ball.move(dx: 10, dy: 0)
/// ```
///
/// Positions are in pixels from the top left corner.
@MainActor
public final class Canvas: Widget {
    override class var command: String { "canvas" }

    /// Everything on the canvas, from back to front.
    public private(set) var items: [CanvasItem] = []
    private var describedItems: [CanvasItem] = []
    /// A container for each widget on the canvas. It lives as long as the
    /// widget has an item.
    private var hosts: [ObjectIdentifier: VStack] = [:]

    /// The background color.
    public var background: Color {
        get { option("-background", default: .windowBackground) }
        set { setOption("-background", newValue) }
    }

    /// Creates an empty canvas. The width and height are in pixels.
    public init(width: Int = 400, height: Int = 300, background: Color = .windowBackground) {
        super.init()
        setOption("-width", width)
        setOption("-height", height)
        setOption("-highlightthickness", 0)
        self.background = background
    }

    /// Creates a canvas from a list of items, from back to front. It's
    /// redrawn when its state changes.
    ///
    /// This one draws a bar chart:
    ///
    /// ```swift
    /// Canvas(width: 200, height: 100) {
    ///     for (index, value) in values.enumerated() {
    ///         Rectangle(CGRect(x: index * 20, y: 100 - value, width: 15, height: value), fill: .accent)
    ///     }
    /// }
    /// ```
    public convenience init(
        width: Int = 400, height: Int = 300, background: Color = .windowBackground,
        @ListBuilder<CanvasItem> drawing: @escaping @MainActor () -> [CanvasItem]
    ) {
        self.init(width: width, height: height, background: background)
        follow { [weak self] in
            let items = drawing()
            guard let self else { return }
            Effect.untracked { self.replaceDescribedItems(with: items) }
        }
    }

    /// Adds an item in front of the others, and returns it.
    @discardableResult
    public func add<Item: CanvasItem>(_ item: Item) -> Item {
        item.canvas?.remove(item)
        if let item = item as? CanvasWidget { makeHost(for: item.widget) }
        item.canvas = self
        items.append(item)
        item.draw()
        return item
    }

    /// Removes an item.
    public func remove(_ item: CanvasItem) { remove(item, keepingHost: false) }

    private func remove(_ item: CanvasItem, keepingHost: Bool) {
        guard let index = items.firstIndex(where: { $0 === item }) else { return }
        items.remove(at: index)
        item.erase()
        item.canvas = nil
        if !keepingHost, let item = item as? CanvasWidget {
            hosts.removeValue(forKey: ObjectIdentifier(item.widget))?.detach()
        }
    }

    /// Removes everything.
    public func removeAll() {
        for item in items {
            item.erase()
            item.canvas = nil
        }
        items = []
        describedItems = []
        for host in hosts.values { host.detach() }
        hosts = [:]
    }

    private func replaceDescribedItems(with newItems: [CanvasItem]) {
        // A widget that is still there keeps its window, and with it the focus.
        let kept = Set(newItems.compactMap { ($0 as? CanvasWidget).map { ObjectIdentifier($0.widget) } })
        for item in describedItems {
            let isKept = (item as? CanvasWidget).map { kept.contains(ObjectIdentifier($0.widget)) } ?? false
            remove(item, keepingHost: isKept)
        }
        for item in newItems { add(item) }
        describedItems = newItems
    }

    /// Moves an item in front of the others.
    public func bringToFront(_ item: CanvasItem) {
        guard let index = items.firstIndex(where: { $0 === item }) else { return }
        items.append(items.remove(at: index))
        item.raise()
    }

    // MARK: Finding items

    /// Returns the items at a point, front to back. Hidden items don't count.
    ///
    /// ```swift
    /// canvas.on(.click) { mouse in
    ///     selected = canvas.items(at: mouse.location).first
    /// }
    /// ```
    ///
    /// A shape without a fill is found only along its outline. The array is
    /// empty while the canvas isn't on screen.
    ///
    /// - Parameters:
    ///   - point: Where to look.
    ///   - tolerance: How far away an item can be, in pixels. This makes thin
    ///     lines easier to hit.
    public func items(at point: CGPoint, tolerance: Double = 0) -> [CanvasItem] {
        find("overlapping", CGRect(origin: point, size: .zero).insetBy(dx: -tolerance, dy: -tolerance))
    }

    /// Returns the items in a rectangle, front to back. Hidden items don't
    /// count.
    ///
    /// Items that are partly inside are included. Pass `fullyInside: true` to
    /// leave those out. The array is empty while the canvas isn't on screen.
    public func items(in area: CGRect, fullyInside: Bool = false) -> [CanvasItem] {
        find(fullyInside ? "enclosed" : "overlapping", area)
    }

    /// Returns the visible item closest to a point, or `nil` if there isn't
    /// one or the canvas isn't on screen. If several are as close, you get the
    /// one in front.
    public func closestItem(to point: CGPoint) -> CanvasItem? {
        guard let corePath else { return nil }
        return itemsWithNumbers(tk.run(corePath, "find", "closest", point.x, point.y).list).first
    }

    private func find(_ how: String, _ area: CGRect) -> [CanvasItem] {
        guard let corePath else { return [] }
        let found = tk.run(corePath, "find", how, area.minX, area.minY, area.maxX, area.maxY)
        return itemsWithNumbers(found.list)
    }

    /// Returns the items with Tk's numbers, front to back.
    private func itemsWithNumbers(_ numbers: [String]) -> [CanvasItem] {
        let numbers = Set(numbers)
        return items.reversed().filter { $0.isVisible && $0.number.map(numbers.contains) ?? false }
    }

    // MARK: Exporting

    /// Returns the drawing as PostScript, for printing or converting to PDF.
    ///
    /// The canvas has to be on screen. Its background isn't included, and
    /// colors that depend on the theme are exported as they look now.
    ///
    /// - Parameter area: The part to export, or `nil` for the whole canvas.
    /// - Throws: ``TkError/commandFailed(_:)`` if the canvas isn't on screen.
    public func postScript(of area: CGRect? = nil) throws(TkError) -> String {
        guard let corePath else { throw .commandFailed("the canvas isn't on screen") }
        // Makes sure that the canvas has its final size.
        tk.run("update", "idletasks")
        let area = area ?? CGRect(origin: .zero, size: size)
        return try tk.attempt(
            corePath, "postscript", "-x", area.minX, "-y", area.minY,
            "-width", area.width, "-height", area.height
        ).string
    }

    /// Saves the drawing as a PostScript file. See ``postScript(of:)``.
    public func writePostScript(of area: CGRect? = nil, to url: URL) throws {
        try postScript(of: area).write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: Widgets

    /// Moves a widget here from wherever it was.
    private func makeHost(for widget: Widget) {
        let key = ObjectIdentifier(widget)
        if let canvas = widget.parent?.parent as? Canvas,
            let item = canvas.items.first(where: { ($0 as? CanvasWidget)?.widget === widget })
        {
            canvas.remove(item, keepingHost: canvas === self)
        }
        if let host = hosts[key] {
            if widget.parent === host { return }
            host.detach()
        }
        let host = VStack { [widget] }
        host.parent = self
        hosts[key] = host
    }

    /// Returns the path of the Tk window to show for a widget.
    func hostPath(for widget: Widget) -> String? {
        guard let corePath, let host = hosts[ObjectIdentifier(widget)] else { return nil }
        if !host.isRealized { host.realize(under: corePath) }
        return host.path
    }

    // MARK: Life cycle

    override func didRealize() {
        super.didRealize()
        for item in items { item.draw() }
    }

    override func tearDown() {
        for item in items { item.forget() }
        for host in hosts.values { host.tearDown() }
        super.tearDown()
    }

    override func setEffectsPaused(_ isPaused: Bool) {
        super.setEffectsPaused(isPaused)
        for host in hosts.values { host.setEffectsPaused(isPaused) }
    }

    override func themeDidChange() {
        super.themeDidChange()
        for item in items { item.themeDidChange() }
    }

    override func updateEnabled() {
        guard let corePath else { return }
        tk.run(corePath, "configure", "-state", shouldBeEnabled ? "normal" : "disabled")
        for host in hosts.values { host.updateEnabled() }
    }
}
