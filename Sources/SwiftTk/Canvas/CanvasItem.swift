import Foundation

/// Something drawn on a ``Canvas``, such as a ``Line``, ``Rectangle``, or
/// ``CanvasText``.
@MainActor
public class CanvasItem {
    /// Tk's name for this kind of item.
    class var kind: String { preconditionFailure("\(self) has no Tk kind") }

    /// The canvas the item is on.
    public internal(set) weak var canvas: Canvas?

    /// The points that define the item's position and shape.
    var points: [CGPoint] {
        didSet { run("coords") { [coordinates] } }
    }

    /// Whether the item is visible.
    public var isVisible = true {
        didSet { setOption("-state", isVisible ? "normal" : "hidden") }
    }

    private var options: [TkOption] = []
    private var eventHandlers: [(sequences: [String], handler: RawEventHandler)] = []
    /// Tk's number for the item while it's on screen.
    private var number: String?
    private let callbacks = CallbackBag()

    init(points: [CGPoint]) { self.points = points }

    /// Moves the item right by `dx` and down by `dy` pixels.
    public func move(dx: Double, dy: Double) {
        points = points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
    }

    /// Runs an action when something happens in the item, such as a click.
    @discardableResult
    public func on<Payload>(
        _ event: EventKind<Payload>, perform action: @escaping @MainActor (Payload) -> Void
    ) -> Self {
        let handler = event.handler(preventDefault: false, action) { nil }
        eventHandlers.append((event.sequences(), handler))
        if number != nil { bind(event.sequences(), handler) }
        return self
    }

    // MARK: Options

    func option<Value>(_ name: String, default fallback: Value) -> Value {
        options.first { $0.name == name }?.value as? Value ?? fallback
    }

    func setOption(_ name: String, _ value: any TclRepresentable) {
        if let index = options.firstIndex(where: { $0.name == name }) {
            options[index].value = value
        } else {
            options.append((name, value))
        }
        run("itemconfigure") { [name, value] }
    }

    // MARK: Drawing

    private var coordinates: [CGFloat] { points.flatMap { [$0.x, $0.y] } }

    /// Runs a canvas command for this item, if it's on screen.
    private func run(_ command: String, arguments: () -> [any TclRepresentable] = { [] }) {
        guard let number, let path = canvas?.corePath else { return }
        Runtime.shared.interpreter.run(words: [path, command, number] + arguments())
    }

    func draw() {
        guard number == nil, let path = canvas?.corePath else { return }
        let words: [any TclRepresentable] = [path, "create", Self.kind, coordinates]
        number = Runtime.shared.interpreter.run(words: words + options.flatMap { [$0.name, $0.value] }).string
        for (sequences, handler) in eventHandlers { bind(sequences, handler) }
    }

    private func bind(_ sequences: [String], _ handler: @escaping RawEventHandler) {
        let script = RawEvent.script(for: handler, in: callbacks)
        for sequence in sequences { run("bind") { [sequence, "+" + script] } }
    }

    func erase() {
        run("delete")
        forget()
    }

    /// Forgets the item's number after the canvas is gone.
    func forget() {
        number = nil
        callbacks.removeAll()
    }

    func raise() { run("raise") }
}

// MARK: - Shapes

/// A shape with a fill and an outline: ``Rectangle``, ``Oval``, ``Arc``, or
/// ``Polygon``.
@MainActor
public class Shape: CanvasItem {
    /// The color inside, or `nil` for none.
    public var fill: Color? {
        get { option("-fill", default: OptionalColor(color: nil)).color }
        set { setOption("-fill", OptionalColor(color: newValue)) }
    }

    /// The color of the outline, or `nil` for none.
    public var stroke: Color? {
        get { option("-outline", default: OptionalColor(color: nil)).color }
        set { setOption("-outline", OptionalColor(color: newValue)) }
    }

    /// The width of the outline, in pixels.
    public var lineWidth: Double {
        get { option("-width", default: 1) }
        set { setOption("-width", newValue) }
    }

    init(points: [CGPoint], fill: Color?, stroke: Color?, lineWidth: Double) {
        super.init(points: points)
        self.fill = fill
        self.stroke = stroke
        self.lineWidth = lineWidth
    }
}

/// A shape that fits in a rectangle: ``Rectangle``, ``Oval``, or ``Arc``.
@MainActor
public class FramedShape: Shape {
    /// The rectangle around the shape.
    public var frame: CGRect {
        get {
            CGRect(
                x: points[0].x, y: points[0].y,
                width: points[1].x - points[0].x, height: points[1].y - points[0].y)
        }
        set { points = newValue.corners }
    }

    init(frame: CGRect, fill: Color?, stroke: Color?, lineWidth: Double) {
        super.init(points: frame.corners, fill: fill, stroke: stroke, lineWidth: lineWidth)
    }
}

/// A rectangle on a ``Canvas``.
@MainActor
public final class Rectangle: FramedShape {
    override class var kind: String { "rectangle" }

    /// Creates a rectangle. Pass `nil` for no fill or no outline.
    public init(_ frame: CGRect, fill: Color? = nil, stroke: Color? = nil, lineWidth: Double = 1) {
        super.init(frame: frame, fill: fill, stroke: stroke, lineWidth: lineWidth)
    }
}

/// An oval or circle on a ``Canvas``.
@MainActor
public final class Oval: FramedShape {
    override class var kind: String { "oval" }

    /// Creates an oval that fills a rectangle. Pass `nil` for no fill or no
    /// outline.
    public init(_ frame: CGRect, fill: Color? = nil, stroke: Color? = nil, lineWidth: Double = 1) {
        super.init(frame: frame, fill: fill, stroke: stroke, lineWidth: lineWidth)
    }

    /// Creates a circle. Pass `nil` for no fill or no outline.
    public convenience init(
        center: CGPoint, radius: Double, fill: Color? = nil, stroke: Color? = nil, lineWidth: Double = 1
    ) {
        let frame = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        self.init(frame, fill: fill, stroke: stroke, lineWidth: lineWidth)
    }
}

/// Part of an oval on a ``Canvas``, such as a slice of a pie chart.
@MainActor
public final class Arc: FramedShape {
    /// How to join the two ends of an arc.
    public enum Style: String, Sendable {
        /// Lines to the center, like a slice of pie.
        case pie = "pieslice"
        /// A straight line between the ends.
        case chord
        /// No lines.
        case open = "arc"
    }

    override class var kind: String { "arc" }

    /// Creates an arc.
    ///
    /// Angles are in degrees, counterclockwise from the right. This is the
    /// top half of a circle:
    ///
    /// ```swift
    /// let dome = Arc(in: CGRect(x: 0, y: 0, width: 100, height: 100), start: 0, sweep: 180)
    /// ```
    ///
    /// - Parameters:
    ///   - frame: The rectangle around the whole oval.
    ///   - start: The angle to start at.
    ///   - sweep: How far to go from there.
    ///   - style: How to join the ends.
    ///   - fill: The color inside, or `nil` for none.
    ///   - stroke: The color of the outline, or `nil` for none.
    ///   - lineWidth: The width of the outline, in pixels.
    public init(
        in frame: CGRect, start: Double, sweep: Double, style: Style = .pie,
        fill: Color? = nil, stroke: Color? = nil, lineWidth: Double = 1
    ) {
        super.init(frame: frame, fill: fill, stroke: stroke, lineWidth: lineWidth)
        setOption("-style", style.rawValue)
        setOption("-start", start)
        // Tk draws nothing for a full turn.
        setOption("-extent", abs(sweep) >= 360 ? (sweep < 0 ? -359.999 : 359.999) : sweep)
    }

    /// The angle where the arc starts, in degrees counterclockwise from the
    /// right.
    public var start: Double {
        get { option("-start", default: 0) }
        set { setOption("-start", newValue) }
    }

    /// How far the arc goes, in degrees counterclockwise.
    public var sweep: Double {
        get { option("-extent", default: 90) }
        set { setOption("-extent", abs(newValue) >= 360 ? (newValue < 0 ? -359.999 : 359.999) : newValue) }
    }
}

/// A closed shape with straight sides on a ``Canvas``.
@MainActor
public final class Polygon: Shape {
    override class var kind: String { "polygon" }

    /// The corners, in order.
    public var corners: [CGPoint] {
        get { points }
        set {
            precondition(newValue.count >= 3, "A polygon has at least three corners")
            points = newValue
        }
    }

    /// Creates a polygon from three or more corners. The last one connects to
    /// the first.
    public init(_ corners: [CGPoint], fill: Color? = nil, stroke: Color? = nil, lineWidth: Double = 1) {
        precondition(corners.count >= 3, "A polygon has at least three corners")
        super.init(points: corners, fill: fill, stroke: stroke, lineWidth: lineWidth)
    }
}

// MARK: - Lines

/// A line through two or more points on a ``Canvas``.
@MainActor
public final class Line: CanvasItem {
    /// Which ends of a line have arrowheads.
    public enum Arrows: String, Sendable {
        /// Neither end.
        case none
        /// The first point.
        case start = "first"
        /// The last point.
        case end = "last"
        /// Both ends.
        case both
    }

    override class var kind: String { "line" }

    /// The points the line goes through.
    public var path: [CGPoint] {
        get { points }
        set {
            precondition(newValue.count >= 2, "A line has at least two points")
            points = newValue
        }
    }

    /// The color of the line.
    public var color: Color {
        get { option("-fill", default: .text) }
        set { setOption("-fill", newValue) }
    }

    /// The width of the line, in pixels.
    public var width: Double {
        get { option("-width", default: 1) }
        set { setOption("-width", newValue) }
    }

    /// Whether to draw a smooth curve instead of corners.
    public var isSmooth: Bool {
        get { option("-smooth", default: false) }
        set { setOption("-smooth", newValue) }
    }

    /// The lengths of dashes and gaps, in turn and in pixels. Empty for a
    /// solid line.
    public var dashes: [Int] {
        get { option("-dash", default: []) }
        set { setOption("-dash", newValue) }
    }

    /// Creates a line through two or more points.
    ///
    /// - Parameters:
    ///   - path: The points.
    ///   - color: The color of the line.
    ///   - width: The width of the line, in pixels.
    ///   - isSmooth: Whether to draw a smooth curve instead of corners.
    ///   - arrows: Which ends have arrowheads.
    public init(
        _ path: [CGPoint], color: Color = .text, width: Double = 1,
        isSmooth: Bool = false, arrows: Arrows = .none
    ) {
        precondition(path.count >= 2, "A line has at least two points")
        super.init(points: path)
        self.color = color
        self.width = width
        self.isSmooth = isSmooth
        setOption("-arrow", arrows.rawValue)
        setOption("-capstyle", "round")
        setOption("-joinstyle", "round")
    }

    /// Creates a straight line between two points.
    public convenience init(
        from start: CGPoint, to end: CGPoint, color: Color = .text, width: Double = 1, arrows: Arrows = .none
    ) {
        self.init([start, end], color: color, width: width, arrows: arrows)
    }
}

// MARK: - Text and images

/// Text on a ``Canvas``.
@MainActor
public final class CanvasText: CanvasItem {
    override class var kind: String { "text" }

    /// The center of the text.
    public var center: CGPoint {
        get { points[0] }
        set { points = [newValue] }
    }

    /// The text. Use `\n` for a new line.
    public var text: String {
        get { option("-text", default: "") }
        set { setOption("-text", newValue) }
    }

    /// The font of the text.
    public var font: Font {
        get { option("-font", default: .body) }
        set { setOption("-font", newValue) }
    }

    /// The color of the text.
    public var color: Color {
        get { option("-fill", default: .text) }
        set { setOption("-fill", newValue) }
    }

    /// Creates text centered on a point.
    public init(_ text: String, center: CGPoint, font: Font = .body, color: Color = .text) {
        super.init(points: [center])
        self.text = text
        self.font = font
        self.color = color
    }
}

/// An image on a ``Canvas``.
@MainActor
public final class CanvasImage: CanvasItem {
    override class var kind: String { "image" }

    /// The center of the image.
    public var center: CGPoint {
        get { points[0] }
        set { points = [newValue] }
    }

    /// Creates an image centered on a point.
    public init(_ image: Image, center: CGPoint) {
        super.init(points: [center])
        setOption("-image", ImageOption(image: image))
    }
}

/// A color option that can be empty.
private struct OptionalColor: TclRepresentable {
    let color: Color?
    var tclValue: TclValue { color?.tclValue ?? .string("") }
}

extension CGRect {
    fileprivate var corners: [CGPoint] { [CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: maxY)] }
}
