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
            for item in self.describedItems { self.remove(item) }
            for item in items { self.add(item) }
            self.describedItems = items
        }
    }

    /// Adds an item in front of the others, and returns it.
    @discardableResult
    public func add<Item: CanvasItem>(_ item: Item) -> Item {
        item.canvas?.remove(item)
        item.canvas = self
        items.append(item)
        item.draw()
        return item
    }

    /// Removes an item.
    public func remove(_ item: CanvasItem) {
        guard let index = items.firstIndex(where: { $0 === item }) else { return }
        items.remove(at: index)
        item.erase()
        item.canvas = nil
    }

    /// Removes everything.
    public func removeAll() {
        for item in items {
            item.erase()
            item.canvas = nil
        }
        items = []
        describedItems = []
    }

    /// Moves an item in front of the others.
    public func bringToFront(_ item: CanvasItem) {
        guard let index = items.firstIndex(where: { $0 === item }) else { return }
        items.append(items.remove(at: index))
        item.raise()
    }

    override func didRealize() {
        super.didRealize()
        for item in items { item.draw() }
    }

    override func tearDown() {
        for item in items { item.forget() }
        super.tearDown()
    }

    override func updateEnabled() {
        guard let corePath else { return }
        tk.run(corePath, "configure", "-state", shouldBeEnabled ? "normal" : "disabled")
    }
}
