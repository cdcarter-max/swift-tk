import Foundation

/// A corner, side, or the center of something.
///
/// On a ``Canvas``, it says which part of an item goes at the item's position:
///
/// ```swift
/// // Ends at x = 40, for labels left of a chart.
/// CanvasText("100%", at: CGPoint(x: 40, y: 20), anchor: .trailing)
/// ```
public enum Anchor: String, CaseIterable, Sendable {
    /// The top left corner.
    case topLeading = "nw"
    /// The middle of the top.
    case top = "n"
    /// The top right corner.
    case topTrailing = "ne"
    /// The middle of the left side.
    case leading = "w"
    /// The center.
    case center = "center"
    /// The middle of the right side.
    case trailing = "e"
    /// The bottom left corner.
    case bottomLeading = "sw"
    /// The middle of the bottom.
    case bottom = "s"
    /// The bottom right corner.
    case bottomTrailing = "se"
}

/// A canvas item placed at a point: ``CanvasText``, ``CanvasImage``, or
/// ``CanvasWidget``.
@MainActor
public class AnchoredItem: CanvasItem {
    /// The point the item is placed at. ``anchor`` says which part of the item
    /// goes there.
    public var position: CGPoint {
        get { points[0] }
        set { points = [newValue] }
    }

    /// The part of the item that goes at ``position``.
    public var anchor: Anchor {
        get { Anchor(rawValue: option("-anchor", default: "center")) ?? .center }
        set { setOption("-anchor", newValue.rawValue) }
    }

    /// The center of the item.
    ///
    /// Setting this also sets ``anchor`` to ``Anchor/center``. With any other
    /// anchor, the center is known only while the item is on screen. Until
    /// then, this is the same as ``position``.
    public var center: CGPoint {
        get {
            guard anchor != .center, let bounds else { return position }
            return CGPoint(x: bounds.midX, y: bounds.midY)
        }
        set {
            if anchor != .center { anchor = .center }
            position = newValue
        }
    }

    init(position: CGPoint, anchor: Anchor) {
        super.init(points: [position])
        if anchor != .center { self.anchor = anchor }
    }
}

// MARK: - Text

/// Text on a canvas.
///
/// ```swift
/// CanvasText("Sales", center: CGPoint(x: 100, y: 20), font: .title)
/// CanvasText("January", at: CGPoint(x: 10, y: 40), anchor: .topLeading)
/// ```
@MainActor
public final class CanvasText: AnchoredItem {
    override class var kind: String { "text" }

    /// The text. Use `\n` for a new line.
    public var text: String {
        get { option("-text", default: "") }
        set { setOption("-text", newValue) }
    }

    /// The font.
    public var font: Font {
        get { option("-font", default: .body) }
        set { setOption("-font", newValue) }
    }

    /// The color of the text.
    public var color: Color {
        get { option("-fill", default: .text) }
        set { setOption("-fill", newValue) }
    }

    /// The width at which text wraps, in pixels. By default, it doesn't.
    public var wrapWidth: Int? {
        get { option("-width", default: 0) == 0 ? nil : option("-width", default: 0) }
        set { setOption("-width", newValue ?? 0) }
    }

    /// How to align text with several lines.
    public var lineAlignment: HorizontalAlignment {
        get { .init(tkSide: option("-justify", default: "left")) }
        set { setOption("-justify", newValue.tkSide) }
    }

    /// How far the text is turned around its ``AnchoredItem/position``, in
    /// degrees counterclockwise.
    public var angle: Double {
        get { option("-angle", default: 0) }
        set { setOption("-angle", newValue) }
    }

    /// Creates text around a center point.
    public init(_ text: String, center: CGPoint, font: Font = .body, color: Color = .text) {
        super.init(position: center, anchor: .center)
        self.text = text
        self.font = font
        self.color = color
    }

    /// Creates text next to a point.
    ///
    /// - Parameters:
    ///   - text: The text.
    ///   - position: The point.
    ///   - anchor: The part of the text that goes at the point.
    ///   - font: The font.
    ///   - color: The color of the text.
    ///   - wrapWidth: The width at which text wraps, in pixels.
    ///   - lineAlignment: How to align text with several lines.
    ///   - angle: How far to turn the text around the point, in degrees
    ///     counterclockwise.
    public init(
        _ text: String, at position: CGPoint, anchor: Anchor, font: Font = .body, color: Color = .text,
        wrapWidth: Int? = nil, lineAlignment: HorizontalAlignment = .leading, angle: Double = 0
    ) {
        super.init(position: position, anchor: anchor)
        self.text = text
        self.font = font
        self.color = color
        self.wrapWidth = wrapWidth
        self.lineAlignment = lineAlignment
        self.angle = angle
    }
}

// MARK: - Images

/// An image on a canvas.
@MainActor
public final class CanvasImage: AnchoredItem {
    override class var kind: String { "image" }

    /// Creates an image around a center point.
    public init(_ image: Image, center: CGPoint) {
        super.init(position: center, anchor: .center)
        setOption("-image", ImageOption(image: image))
    }

    /// Creates an image next to a point. The anchor is the part of the image
    /// that goes at the point.
    public init(_ image: Image, at position: CGPoint, anchor: Anchor) {
        super.init(position: position, anchor: anchor)
        setOption("-image", ImageOption(image: image))
    }
}

// MARK: - Widgets

/// A widget on a canvas, such as a ``Button`` or ``TextField``.
///
/// ```swift
/// canvas.add(CanvasWidget(Button("Zoom In") { zoom *= 2 }, at: .zero, anchor: .topLeading))
/// ```
///
/// Widgets are always in front of shapes, text, and images. To respond to
/// events, use the widget's own ``Modifiable/on(_:preventDefault:perform:)``.
///
/// If the canvas redraws when its state changes, create the widget outside the
/// braces. Otherwise each redraw makes a new one, and a text field would lose
/// focus as the user types.
@MainActor
public final class CanvasWidget: AnchoredItem {
    override class var kind: String { "window" }

    /// The widget.
    public let widget: Widget

    /// The width to give the widget, in pixels, or `nil` for its natural width.
    /// Use ``Modifiable/expand(_:)`` to make the widget fill it.
    public var width: Int? {
        get { option("-width", default: 0) == 0 ? nil : option("-width", default: 0) }
        set { setOption("-width", newValue ?? 0) }
    }

    /// The height to give the widget, in pixels, or `nil` for its natural
    /// height. Use ``Modifiable/expand(_:)`` to make the widget fill it.
    public var height: Int? {
        get { option("-height", default: 0) == 0 ? nil : option("-height", default: 0) }
        set { setOption("-height", newValue ?? 0) }
    }

    /// Creates an item that shows a widget. A widget can be in only one place,
    /// so adding the item to a canvas takes the widget from where it was.
    ///
    /// - Parameters:
    ///   - widget: The widget.
    ///   - position: Where to put it.
    ///   - anchor: The part of the widget that goes at the position.
    ///   - width: The width, or `nil` for the natural width.
    ///   - height: The height, or `nil` for the natural height.
    public init(
        _ widget: Widget, at position: CGPoint, anchor: Anchor = .center, width: Int? = nil, height: Int? = nil
    ) {
        self.widget = widget
        super.init(position: position, anchor: anchor)
        self.width = width
        self.height = height
    }

    override func draw() {
        guard number == nil, let path = canvas?.hostPath(for: widget) else { return }
        setOption("-window", path)
        super.draw()
        raiseWindow()
    }

    override func raise() {
        super.raise()
        raiseWindow()
    }

    /// Tk keeps the order of windows apart from that of other items.
    private func raiseWindow() {
        if let path = canvas?.hostPath(for: widget) { Runtime.shared.interpreter.run("raise", path) }
    }
}
