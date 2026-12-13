/// Rows of widgets with aligned columns.
///
/// ```swift
/// Grid {
///     GridRow { Label("Name"); TextField($name) }
///     GridRow { Label("Email"); TextField($email) }
/// }
/// ```
///
/// Extra width goes to columns that contain an expanding widget, such as a
/// ``TextField``. Use ``Modifiable/columnSpan(_:)`` for a widget that covers
/// several columns.
@MainActor
public final class Grid: Container {
    override class var command: String { "ttk::frame" }

    private let rowStarts: RowStarts
    private let alignment: HorizontalAlignment
    private let columnSpacing: Int
    private let rowSpacing: Int

    /// Records where each row starts, because the container keeps its
    /// children in one flat array.
    private final class RowStarts { var rows: [[Widget]] = [] }

    /// Creates a grid.
    ///
    /// - Parameters:
    ///   - alignment: How to align widgets narrower than their column.
    ///   - columnSpacing: The space between columns, in pixels.
    ///   - rowSpacing: The space between rows, in pixels.
    ///   - content: The rows, from top to bottom.
    public init(
        alignment: HorizontalAlignment = .leading, columnSpacing: Int = 8, rowSpacing: Int = 8,
        @ListBuilder<GridRow> content: @escaping @MainActor () -> [GridRow]
    ) {
        let rowStarts = RowStarts()
        self.rowStarts = rowStarts
        self.alignment = alignment
        self.columnSpacing = columnSpacing
        self.rowSpacing = rowSpacing
        super.init {
            rowStarts.rows = content().map(\.widgets)
            return rowStarts.rows.flatMap { $0 }
        }
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set {
        children.filter(\.isVisible).reduce(into: []) { $0.formUnion($1.expansion(along: nil)) }
    }

    override func arrangeChildren() {
        guard let master = childParentPath else { return }
        var plan = GridPlan()
        for (row, widgets) in rowStarts.rows.enumerated() {
            var column = 0
            for widget in widgets {
                defer { column += widget.layout.columnSpan }
                guard widget.isVisible else {
                    widget.path.map(hideChild)
                    continue
                }
                let cell = GridPlan.Cell(
                    widget: widget, row: row, column: column,
                    gapBefore: (column == 0 ? 0 : columnSpacing, row == 0 ? 0 : rowSpacing),
                    horizontal: alignment, vertical: .center
                )
                plan.place(cell, expansion: widget.expansion(along: nil))
            }
        }
        plan.apply(in: master, along: nil)
    }
}

/// A row in a ``Grid``.
@MainActor
public struct GridRow {
    let widgets: [Widget]

    /// Creates a row with one widget per column.
    public init(@ListBuilder<Widget> content: () -> [Widget]) { widgets = content() }
}
