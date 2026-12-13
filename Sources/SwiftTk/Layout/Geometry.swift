/// Horizontal or vertical.
public enum Axis: Sendable {
    /// Left to right.
    case horizontal
    /// Top to bottom.
    case vertical

    /// One axis, both, or neither.
    public struct Set: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        /// Only horizontal.
        public static let horizontal = Set(rawValue: 1)
        /// Only vertical.
        public static let vertical = Set(rawValue: 2)
        /// Horizontal and vertical.
        public static let both: Set = [.horizontal, .vertical]

        /// Creates a set with one axis.
        public init(_ axis: Axis) { self = axis == .horizontal ? .horizontal : .vertical }
    }

    var opposite: Axis { self == .horizontal ? .vertical : .horizontal }
    var tkName: String { self == .horizontal ? "horizontal" : "vertical" }
}

/// Left, center, or right.
public enum HorizontalAlignment: Sendable {
    /// Left.
    case leading
    /// Center.
    case center
    /// Right.
    case trailing
}

/// Top, center, or bottom.
public enum VerticalAlignment: Sendable {
    /// Top.
    case top
    /// Center.
    case center
    /// Bottom.
    case bottom
}

/// One or more sides of a rectangle.
public struct Edges: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// The top edge.
    public static let top = Edges(rawValue: 1)
    /// The bottom edge.
    public static let bottom = Edges(rawValue: 2)
    /// The left edge.
    public static let leading = Edges(rawValue: 4)
    /// The right edge.
    public static let trailing = Edges(rawValue: 8)
    /// The left and right edges.
    public static let horizontal: Edges = [.leading, .trailing]
    /// The top and bottom edges.
    public static let vertical: Edges = [.top, .bottom]
    /// All four edges.
    public static let all: Edges = [.horizontal, .vertical]
}

struct Insets {
    var top = 0, bottom = 0, leading = 0, trailing = 0

    mutating func add(_ amount: Int, to edges: Edges) {
        if edges.contains(.top) { top += amount }
        if edges.contains(.bottom) { bottom += amount }
        if edges.contains(.leading) { leading += amount }
        if edges.contains(.trailing) { trailing += amount }
    }
}

/// The layout preferences of a widget.
struct LayoutOptions {
    var padding = Insets()
    /// Where the widget expands, or `nil` for its usual behavior.
    var expansion: Axis.Set?
    var horizontalAlignment: HorizontalAlignment?
    var verticalAlignment: VerticalAlignment?
    var minWidth = 0
    var minHeight = 0
    var columnSpan = 1
}
