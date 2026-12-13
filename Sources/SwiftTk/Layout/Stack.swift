/// A container that arranges widgets in a line, such as ``VStack``,
/// ``HStack``, or ``GroupBox``.
@MainActor
public class Stack: Container {
    override class var command: String { "ttk::frame" }

    let axis: Axis
    private let spacing: Int
    private let horizontal: HorizontalAlignment
    private let vertical: VerticalAlignment

    init(
        axis: Axis, spacing: Int,
        horizontal: HorizontalAlignment = .center, vertical: VerticalAlignment = .center,
        content: @escaping @MainActor () -> [Widget]
    ) {
        self.axis = axis
        self.spacing = spacing
        self.horizontal = horizontal
        self.vertical = vertical
        super.init(content: content)
    }

    /// A stack expands wherever one of its children does.
    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set {
        children.filter(\.isVisible).reduce(into: []) { $0.formUnion($1.expansion(along: axis)) }
    }

    override func arrangeChildren() {
        guard let master = childParentPath else { return }
        var plan = GridPlan()
        for child in children {
            guard child.isVisible else {
                child.path.map(hideChild)
                continue
            }
            let index = plan.cells.count
            let gap = index == 0 ? 0 : spacing
            let cell = GridPlan.Cell(
                widget: child,
                row: axis == .vertical ? index : 0,
                column: axis == .horizontal ? index : 0,
                gapBefore: axis == .vertical ? (0, gap) : (gap, 0),
                horizontal: horizontal,
                vertical: vertical
            )
            plan.place(cell, expansion: child.expansion(along: axis))
        }
        // Across the axis there is a single track, which takes all the space so
        // that alignment has an effect.
        if axis == .vertical { plan.stretchColumn(0) } else { plan.stretchRow(0) }
        plan.apply(in: master, along: axis)
    }
}

/// Arranges widgets from top to bottom.
///
/// ```swift
/// VStack(alignment: .leading) {
///     Label("Account", font: .title)
///     Label("Signed in")
/// }
/// ```
@MainActor
public final class VStack: Stack {
    /// Creates a vertical stack.
    ///
    /// - Parameters:
    ///   - alignment: How to align widgets narrower than the stack.
    ///   - spacing: The space between widgets, in pixels.
    ///   - content: The widgets, from top to bottom.
    public init(
        alignment: HorizontalAlignment = .center, spacing: Int = 8,
        @ListBuilder<Widget> content: @escaping @MainActor () -> [Widget]
    ) {
        super.init(axis: .vertical, spacing: spacing, horizontal: alignment, content: content)
    }
}

/// Arranges widgets from left to right.
///
/// ```swift
/// HStack {
///     Label("Name")
///     TextField($name)
/// }
/// ```
@MainActor
public final class HStack: Stack {
    /// Creates a horizontal stack.
    ///
    /// - Parameters:
    ///   - alignment: How to align widgets shorter than the stack.
    ///   - spacing: The space between widgets, in pixels.
    ///   - content: The widgets, from left to right.
    public init(
        alignment: VerticalAlignment = .center, spacing: Int = 8,
        @ListBuilder<Widget> content: @escaping @MainActor () -> [Widget]
    ) {
        super.init(axis: .horizontal, spacing: spacing, vertical: alignment, content: content)
    }
}

/// A vertical stack with a border and a title.
///
/// ```swift
/// GroupBox("Notifications") {
///     Checkbox("Play sounds", isOn: $playsSounds)
///     Checkbox("Show badges", isOn: $showsBadges)
/// }
/// ```
@MainActor
public final class GroupBox: Stack {
    override class var command: String { "ttk::labelframe" }

    /// The text in the border.
    public var title: String {
        get { option("-text", default: "") }
        set { setOption("-text", newValue) }
    }

    /// Creates a group box.
    ///
    /// - Parameters:
    ///   - title: The text in the border. Updates when its state changes.
    ///   - alignment: How to align widgets narrower than the box.
    ///   - spacing: The space between widgets, in pixels.
    ///   - padding: The space inside the border, in pixels.
    ///   - content: The widgets, from top to bottom.
    public init(
        _ title: @autoclosure @escaping @MainActor () -> String,
        alignment: HorizontalAlignment = .leading, spacing: Int = 8, padding: Int = 10,
        @ListBuilder<Widget> content: @escaping @MainActor () -> [Widget]
    ) {
        super.init(axis: .vertical, spacing: spacing, horizontal: alignment, content: content)
        setOption("-padding", padding)
        follow { [weak self] in self?.title = title() }
    }
}

/// Empty space that pushes widgets apart in a stack.
///
/// ```swift
/// HStack {
///     Label("Signed in")
///     Spacer()
///     Button("Sign Out") { signOut() }  // at the right edge
/// }
/// ```
@MainActor
public final class Spacer: Widget {
    override class var command: String { "ttk::frame" }

    /// Creates a spacer.
    public override init() { super.init() }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set {
        parentAxis.map { Axis.Set($0) } ?? .both
    }
}

/// A thin line between widgets.
@MainActor
public final class Divider: Widget {
    override class var command: String { "ttk::separator" }

    /// Creates a divider.
    public override init() { super.init() }

    private var lineAxis: Axis { (parent as? Stack)?.axis.opposite ?? .horizontal }

    override func creationOptions() -> [TkOption] {
        super.creationOptions() + [("-orient", lineAxis.tkName)]
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { Axis.Set(lineAxis) }
}
