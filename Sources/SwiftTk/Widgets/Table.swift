/// A list of rows with one or more columns.
///
/// ```swift
/// Table(files, selection: $selectedID) {
///     Column("Name") { $0.name }
///     Column("Size", width: 80, alignment: .trailing) { "\($0.size) KB" }
///         .sorted { $0.size }
/// }
/// ```
///
/// Rows must be `Identifiable`. That lets the table keep its selection and
/// scroll position when the data changes.
///
/// To let the user select one row, bind `selection` to an optional ID. To let
/// them select several, bind it to a set of IDs.
///
/// For rows that open to show more rows, pass a key path to the nested ones:
///
/// ```swift
/// Table(folders, children: \.subfolders) {
///     Column("Folder") { $0.name }
/// }
/// ```
@MainActor
public final class Table<Row: Identifiable>: ScrollingWidget {
    override class var command: String { "ttk::treeview" }

    private struct Sorting {
        var column: Int
        var isDescending: Bool
    }

    private let columns: [Column<Row>]
    private let outline: KeyPath<Row, [Row]>?
    private let selection: Binding<Set<Row.ID>>

    private var rows: [Row] = []
    private var sorting: Sorting?
    private var activationHandlers: [@MainActor (Row) -> Void] = []

    // What Tk is showing. Its rows have short names of their own.
    private var itemNames: [Row.ID: String] = [:]
    private var shownRows: [String: Row] = [:]
    private var shownCells: [String: [String]] = [:]
    private var nextItem = 1

    /// Creates a table where the user can select several rows.
    ///
    /// - Parameters:
    ///   - rows: The data. Updates when its state changes.
    ///   - children: Where to find nested rows, if there are any.
    ///   - selection: The IDs of the selected rows.
    ///   - lines: The preferred height, in rows.
    ///   - showsHeader: Whether to show column titles.
    ///   - columns: The columns, from left to right.
    public convenience init(
        _ rows: @autoclosure @escaping @MainActor () -> [Row], children: KeyPath<Row, [Row]>? = nil,
        selection: Binding<Set<Row.ID>>, lines: Int = 10, showsHeader: Bool = true,
        @ListBuilder<Column<Row>> columns: () -> [Column<Row>]
    ) {
        self.init(
            rows: rows, outline: children, selection: selection, selectMode: "extended",
            lines: lines, showsHeader: showsHeader, columns: columns())
    }

    /// Creates a table where the user can select one row.
    ///
    /// - Parameters:
    ///   - rows: The data. Updates when its state changes.
    ///   - children: Where to find nested rows, if there are any.
    ///   - selection: The ID of the selected row, or `nil` for none.
    ///   - lines: The preferred height, in rows.
    ///   - showsHeader: Whether to show column titles.
    ///   - columns: The columns, from left to right.
    public convenience init(
        _ rows: @autoclosure @escaping @MainActor () -> [Row], children: KeyPath<Row, [Row]>? = nil,
        selection: Binding<Row.ID?>, lines: Int = 10, showsHeader: Bool = true,
        @ListBuilder<Column<Row>> columns: () -> [Column<Row>]
    ) {
        let set = Binding<Set<Row.ID>>(
            get: { selection.wrappedValue.map { [$0] } ?? [] },
            set: { selection.wrappedValue = $0.first }
        )
        self.init(
            rows: rows, outline: children, selection: set, selectMode: "browse",
            lines: lines, showsHeader: showsHeader, columns: columns())
    }

    /// Creates a table without selection.
    ///
    /// - Parameters:
    ///   - rows: The data. Updates when its state changes.
    ///   - children: Where to find nested rows, if there are any.
    ///   - lines: The preferred height, in rows.
    ///   - showsHeader: Whether to show column titles.
    ///   - columns: The columns, from left to right.
    public convenience init(
        _ rows: @autoclosure @escaping @MainActor () -> [Row], children: KeyPath<Row, [Row]>? = nil,
        lines: Int = 10, showsHeader: Bool = true,
        @ListBuilder<Column<Row>> columns: () -> [Column<Row>]
    ) {
        self.init(
            rows: rows, outline: children, selection: Binding(get: { [] }, set: { _ in }), selectMode: "none",
            lines: lines, showsHeader: showsHeader, columns: columns())
    }

    private init(
        rows: @escaping @MainActor () -> [Row], outline: KeyPath<Row, [Row]>?,
        selection: Binding<Set<Row.ID>>, selectMode: String,
        lines: Int, showsHeader: Bool, columns: [Column<Row>]
    ) {
        precondition(!columns.isEmpty, "A table needs at least one column")
        self.columns = columns
        self.outline = outline
        self.selection = selection
        super.init(scrollBars: .vertical)
        // The first column lives in Tk's "tree" column, which draws the outline.
        setOption("-columns", columns.indices.dropFirst().map { "c\($0)" })
        setOption("-show", showsHeader ? ["tree", "headings"] : ["tree"])
        setOption("-selectmode", selectMode)
        setOption("-height", lines)
        follow { [weak self] in
            let rows = rows()
            self?.rows = rows
            self?.showRows()
        }
        follow { [weak self] in self?.showSelection(selection.wrappedValue) }
        addEventHandler(["<<TreeviewSelect>>"]) { [weak self] _ in
            self?.pullSelectionFromTk()
            return false
        }
        addEventHandler(["<Double-Button-1>", "<Return>"]) { [weak self] event in
            self?.activate(event) ?? false
        }
    }

    /// Runs an action when the user double-clicks a row or presses Return.
    @discardableResult
    public func onActivate(_ action: @escaping @MainActor (Row) -> Void) -> Self {
        activationHandlers.append(action)
        return self
    }

    /// Scrolls to a row, opening the rows around it if necessary.
    public func scroll(to id: Row.ID) {
        if let corePath, let item = itemNames[id] { tk.run(corePath, "see", item) }
    }

    // MARK: Rows

    private func sortedRows(_ rows: [Row]) -> [Row] {
        guard let sorting, let areInOrder = columns[sorting.column].areInOrder else { return rows }
        return rows.sorted { sorting.isDescending ? areInOrder($1, $0) : areInOrder($0, $1) }
    }

    /// Updates Tk's rows to match the data, changing only what's different.
    private func showRows() {
        guard let corePath else { return }
        let oldItems = Set(shownRows.keys)
        var newItems: Set<String> = []
        var childItems: [(parent: String, items: [String])] = []

        func visit(_ rows: [Row], parent: String) {
            var items: [String] = []
            for row in sortedRows(rows) {
                let item = itemName(for: row.id)
                guard newItems.insert(item).inserted else {
                    Diagnostics.report("Two table rows have the ID \(row.id); only the first is shown.")
                    continue
                }
                let cells = columns.map { $0.text(row) }
                if !oldItems.contains(item) {
                    tk.run(corePath, "insert", parent, "end", "-id", item, "-text", cells[0], "-values", Array(cells.dropFirst()))
                } else if shownCells[item] != cells {
                    tk.run(corePath, "item", item, "-text", cells[0], "-values", Array(cells.dropFirst()))
                }
                shownRows[item] = row
                shownCells[item] = cells
                items.append(item)
                if let outline { visit(row[keyPath: outline], parent: item) }
            }
            childItems.append((parent, items))
        }
        visit(rows, parent: "")

        // Setting the order also moves rows between parents, so delete afterwards:
        // deleting a row takes whatever is still below it along.
        for (parent, items) in childItems where tk.run(corePath, "children", parent).list != items {
            let leftover = tk.run(corePath, "children", parent).list.filter { !newItems.contains($0) }
            for (index, item) in items.enumerated() { tk.run(corePath, "move", item, parent, index) }
            if !leftover.isEmpty { tk.run(corePath, "delete", leftover) }
        }
        for item in oldItems.subtracting(newItems) {
            if let id = shownRows[item]?.id { itemNames[id] = nil }
            shownRows[item] = nil
            shownCells[item] = nil
        }
        showSelection(Effect.untracked { selection.wrappedValue })
    }

    private func itemName(for id: Row.ID) -> String {
        if let name = itemNames[id] { return name }
        defer { nextItem += 1 }
        let name = "r\(nextItem)"
        itemNames[id] = name
        return name
    }

    // MARK: Selection

    private var tkSelection: [String] { corePath.map { tk.run($0, "selection").list } ?? [] }

    private func showSelection(_ ids: Set<Row.ID>) {
        guard let corePath else { return }
        let items = ids.compactMap { itemNames[$0] }.filter { shownRows[$0] != nil }
        guard Set(items) != Set(tkSelection) else { return }
        tk.run(corePath, "selection", "set", items)
        if let first = items.first { tk.run(corePath, "focus", first) }
    }

    private func pullSelectionFromTk() {
        let ids = Set(tkSelection.compactMap { shownRows[$0]?.id })
        if ids != selection.wrappedValue { selection.wrappedValue = ids }
    }

    private func activate(_ event: RawEvent) -> Bool {
        guard let corePath, !activationHandlers.isEmpty else { return false }
        let isClick = event.isButtonPress
        let item =
            isClick
            ? tk.run(corePath, "identify", "row", event.location.x, event.location.y).string
            : tk.run(corePath, "focus").string
        guard let row = shownRows[item] else { return false }
        for handler in activationHandlers { handler(row) }
        return false
    }

    // MARK: Columns

    private func columnName(_ index: Int) -> String { index == 0 ? "#0" : "c\(index)" }

    private func sort(by index: Int) {
        if sorting?.column == index {
            sorting?.isDescending.toggle()
        } else {
            sorting = Sorting(column: index, isDescending: false)
        }
        showHeadings()
        showRows()
    }

    private func showHeadings() {
        guard let corePath else { return }
        for (index, column) in columns.enumerated() {
            var title = column.title
            if let sorting, sorting.column == index { title += sorting.isDescending ? " ▼" : " ▲" }
            tk.run(corePath, "heading", columnName(index), "-text", title, "-anchor", column.alignment.tkAnchor)
        }
    }

    override func didRealize() {
        super.didRealize()
        guard let corePath else { return }
        for (index, column) in columns.enumerated() {
            let name = columnName(index)
            tk.run(
                corePath, "column", name, "-width", column.width, "-minwidth", min(40, column.width),
                "-anchor", column.alignment.tkAnchor, "-stretch", column.stretches)
            if column.areInOrder != nil {
                let command = callbacks.command { [weak self] _ in self?.sort(by: index) }
                tk.run(corePath, "heading", name, "-command", command)
            }
        }
        showHeadings()
        itemNames = [:]
        shownRows = [:]
        shownCells = [:]
        showRows()
    }
}

/// A column in a ``Table``.
@MainActor
public struct Column<Row> {
    let title: String
    let width: Int
    let alignment: HorizontalAlignment
    let text: @MainActor (Row) -> String
    private(set) var stretches: Bool
    private(set) var areInOrder: (@MainActor (Row, Row) -> Bool)?

    /// Creates a column.
    ///
    /// - Parameters:
    ///   - title: The text at the top.
    ///   - width: The initial width, in pixels. Columns without a width share
    ///     the remaining space.
    ///   - alignment: How to align the text.
    ///   - text: Returns the text for a row.
    public init(
        _ title: String, width: Int? = nil, alignment: HorizontalAlignment = .leading,
        text: @escaping @MainActor (Row) -> String
    ) {
        self.title = title
        self.width = width ?? 160
        self.alignment = alignment
        self.text = text
        stretches = width == nil
    }

    /// Lets the user sort by this column, using your own comparison.
    ///
    /// Click the column title to sort, and again to reverse. The closure
    /// returns whether its first row comes before its second.
    public func sorted(by areInOrder: @escaping @MainActor (Row, Row) -> Bool) -> Column {
        var copy = self
        copy.areInOrder = areInOrder
        return copy
    }

    /// Lets the user sort by this column. Click the title to sort, and again
    /// to reverse.
    ///
    /// The closure returns the value to compare, which can differ from the
    /// text in the column:
    ///
    /// ```swift
    /// Table(files) {
    ///     Column("Size") { "\($0.size) KB" }
    ///         .sorted { $0.size }
    /// }
    /// ```
    public func sorted(by value: @escaping @MainActor (Row) -> some Comparable) -> Column {
        sorted { value($0) < value($1) }
    }
}


extension HorizontalAlignment {
    var tkAnchor: String {
        switch self {
        case .leading: "w"
        case .center: "center"
        case .trailing: "e"
        }
    }
}
