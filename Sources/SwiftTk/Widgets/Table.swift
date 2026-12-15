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
///
/// A column can also return an `AttributedString`, to give each cell its own
/// color or font.
///
/// Bind `openRows` to a set of IDs to choose which rows are open. Use
/// ``rowStyle(_:)`` to add icons and colors.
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
    private let openIDs: Binding<Set<Row.ID>>
    private let currentRows: @MainActor () -> [Row]

    private var rows: [Row] = []
    private var rowsEffect: Effect?
    private var styleForRow: (@MainActor (Row) -> RowStyle)?
    private var sorting: Sorting?
    private var activationHandlers: [@MainActor (Row) -> Void] = []

    // What Tk is showing. Its rows have short names of their own.
    private struct ShownRow {
        var row: Row
        var cells: [String]
        var cellLooks: [RowStyle.Look]
        /// This also keeps the icon alive while Tk shows it.
        var style: RowStyle
    }

    private var itemNames: [Row.ID: String] = [:]
    private var shownRows: [String: ShownRow] = [:]
    private var openItems: Set<String> = []
    private var nextItem = 1
    /// The Tk tag for each look in use. Rows that look the same share one.
    private var tags: [RowStyle.Look: String] = [:]
    /// Tags to use again, since Tk 8.6 can't delete them.
    private var unusedTags: [String] = []

    /// Creates a table where the user can select several rows.
    ///
    /// - Parameters:
    ///   - rows: The data. Updates when its state changes.
    ///   - children: Where to find nested rows, if there are any.
    ///   - openRows: The IDs of the rows that are open. If you leave this
    ///     out, the table keeps track itself.
    ///   - selection: The IDs of the selected rows.
    ///   - lines: The preferred height, in rows.
    ///   - showsHeader: Whether to show column titles.
    ///   - columns: The columns, from left to right.
    public convenience init(
        _ rows: @autoclosure @escaping @MainActor () -> [Row], children: KeyPath<Row, [Row]>? = nil,
        openRows: Binding<Set<Row.ID>>? = nil, selection: Binding<Set<Row.ID>>, lines: Int = 10, showsHeader: Bool = true,
        @ListBuilder<Column<Row>> columns: () -> [Column<Row>]
    ) {
        self.init(
            rows: rows, outline: children, openRows: openRows, selection: selection, selectMode: "extended",
            lines: lines, showsHeader: showsHeader, columns: columns())
    }

    /// Creates a table where the user can select one row.
    ///
    /// - Parameters:
    ///   - rows: The data. Updates when its state changes.
    ///   - children: Where to find nested rows, if there are any.
    ///   - openRows: The IDs of the rows that are open. If you leave this
    ///     out, the table keeps track itself.
    ///   - selection: The ID of the selected row, or `nil` for none.
    ///   - lines: The preferred height, in rows.
    ///   - showsHeader: Whether to show column titles.
    ///   - columns: The columns, from left to right.
    public convenience init(
        _ rows: @autoclosure @escaping @MainActor () -> [Row], children: KeyPath<Row, [Row]>? = nil,
        openRows: Binding<Set<Row.ID>>? = nil, selection: Binding<Row.ID?>, lines: Int = 10, showsHeader: Bool = true,
        @ListBuilder<Column<Row>> columns: () -> [Column<Row>]
    ) {
        let set = Binding<Set<Row.ID>>(
            get: { selection.wrappedValue.map { [$0] } ?? [] },
            set: { selection.wrappedValue = $0.first }
        )
        self.init(
            rows: rows, outline: children, openRows: openRows, selection: set, selectMode: "browse",
            lines: lines, showsHeader: showsHeader, columns: columns())
    }

    /// Creates a table without selection.
    ///
    /// - Parameters:
    ///   - rows: The data. Updates when its state changes.
    ///   - children: Where to find nested rows, if there are any.
    ///   - openRows: The IDs of the rows that are open. If you leave this
    ///     out, the table keeps track itself.
    ///   - lines: The preferred height, in rows.
    ///   - showsHeader: Whether to show column titles.
    ///   - columns: The columns, from left to right.
    public convenience init(
        _ rows: @autoclosure @escaping @MainActor () -> [Row], children: KeyPath<Row, [Row]>? = nil,
        openRows: Binding<Set<Row.ID>>? = nil, lines: Int = 10, showsHeader: Bool = true,
        @ListBuilder<Column<Row>> columns: () -> [Column<Row>]
    ) {
        self.init(
            rows: rows, outline: children, openRows: openRows,
            selection: Binding(get: { [] }, set: { _ in }), selectMode: "none",
            lines: lines, showsHeader: showsHeader, columns: columns())
    }

    private init(
        rows: @escaping @MainActor () -> [Row], outline: KeyPath<Row, [Row]>?,
        openRows: Binding<Set<Row.ID>>?, selection: Binding<Set<Row.ID>>, selectMode: String,
        lines: Int, showsHeader: Bool, columns: [Column<Row>]
    ) {
        precondition(!columns.isEmpty, "A table needs at least one column")
        self.columns = columns
        self.outline = outline
        self.selection = selection
        let openIDs = openRows ?? State(wrappedValue: []).projectedValue
        self.openIDs = openIDs
        currentRows = rows
        super.init(scrollBars: .vertical)
        // The first column lives in Tk's "tree" column, which draws the outline.
        setOption("-columns", columns.indices.dropFirst().map { "c\($0)" })
        setOption("-show", showsHeader ? ["tree", "headings"] : ["tree"])
        setOption("-selectmode", selectMode)
        setOption("-height", lines)
        follow { [weak self] in self?.showOpenRows(openIDs.wrappedValue) }
        follow { [weak self] in self?.showSelection(selection.wrappedValue) }
        addEventHandler(["<<TreeviewSelect>>"]) { [weak self] _ in
            self?.pullSelectionFromTk()
            return false
        }
        // Tk moves the focus to a row before it reports that it opens or closes.
        addEventHandler(["<<TreeviewOpen>>"]) { [weak self] _ in
            self?.focusedRowChanged(isOpen: true)
            return false
        }
        addEventHandler(["<<TreeviewClose>>"]) { [weak self] _ in
            self?.focusedRowChanged(isOpen: false)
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
        guard let corePath, let item = itemNames[id] else { return }
        // Tk would open the rows above without reporting it.
        var ancestors: Set<Row.ID> = []
        var parent = tk.run(corePath, "parent", item).string
        while let shown = shownRows[parent] {
            ancestors.insert(shown.row.id)
            parent = tk.run(corePath, "parent", parent).string
        }
        if !ancestors.isSubset(of: openRows) { openRows.formUnion(ancestors) }
        tk.run(corePath, "see", item)
    }

    // MARK: Style

    /// Gives rows an icon, colors, or a font.
    ///
    /// ```swift
    /// Table(files) { Column("Name") { $0.name } }
    ///     .rowStyle { file in
    ///         RowStyle(icon: file.isFolder ? folderIcon : nil, color: file.isHidden ? .gray : nil)
    ///     }
    /// ```
    ///
    /// Updates when its state changes. Calling this again replaces the
    /// earlier style.
    @discardableResult
    public func rowStyle(_ style: @escaping @MainActor (Row) -> RowStyle) -> Self {
        styleForRow = style
        if isRealized { followRows() }
        return self
    }

    /// Returns the tag for a look, creating it if necessary.
    private func tag(for look: RowStyle.Look) -> String {
        if let tag = tags[look] { return tag }
        let tag = unusedTags.popLast() ?? "look\(tags.count + 1)"
        if let corePath { tk.run(words: [corePath, "tag", "configure", tag] + look.options) }
        tags[look] = tag
        return tag
    }

    override func themeDidChange() {
        super.themeDidChange()
        guard let corePath else { return }
        for (look, tag) in tags { tk.run(words: [corePath, "tag", "configure", tag] + look.options) }
    }

    private func releaseUnusedTags() {
        let used = Set(shownRows.values.flatMap { [$0.style.look] + $0.cellLooks })
        for (look, tag) in tags where !used.contains(look) {
            tags[look] = nil
            unusedTags.append(tag)
        }
    }

    // MARK: Opening and closing rows

    /// The IDs of the rows that are open.
    ///
    /// ```swift
    /// table.openRows.insert(folder.id)
    /// ```
    public var openRows: Set<Row.ID> {
        get { openIDs.wrappedValue }
        set {
            openIDs.wrappedValue = newValue
            Effect.untracked { showOpenRows(openIDs.wrappedValue) }
        }
    }

    /// Opens every row that has rows inside it.
    public func openAll() {
        guard let outline else { return }
        var ids: Set<Row.ID> = []
        func visit(_ rows: [Row]) {
            for row in rows {
                let children = row[keyPath: outline]
                if !children.isEmpty, ids.insert(row.id).inserted { visit(children) }
            }
        }
        visit(Effect.untracked(currentRows))
        openRows = ids
    }

    /// Closes every row.
    public func closeAll() { openRows = [] }

    private func showOpenRows(_ ids: Set<Row.ID>) {
        guard let corePath else { return }
        let wanted = Set(ids.compactMap { itemNames[$0] })
        for item in wanted.symmetricDifference(openItems) {
            tk.run(corePath, "item", item, "-open", wanted.contains(item))
        }
        openItems = wanted
    }

    private func focusedRowChanged(isOpen: Bool) {
        guard let corePath else { return }
        let item = tk.run(corePath, "focus").string
        guard let id = shownRows[item]?.row.id else { return }
        if isOpen {
            openItems.insert(item)
            if !openIDs.wrappedValue.contains(id) { openIDs.wrappedValue.insert(id) }
        } else {
            openItems.remove(item)
            if openIDs.wrappedValue.contains(id) { openIDs.wrappedValue.remove(id) }
        }
    }

    // MARK: Rows

    /// Shows the rows, and again whenever state they use changes.
    private func followRows() {
        rowsEffect?.pause()
        rowsEffect = Effect { [weak self] in
            guard let self else { return }
            self.rows = self.currentRows()
            self.showRows()
        }
    }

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
                let contents = columns.map { $0.content(row) }
                let cells = contents.map(\.text)
                let cellLooks = contents.map(\.look)
                let style = styleForRow?(row) ?? RowStyle()
                let shown = shownRows[item]
                var options: [any TclRepresentable] = []
                if shown?.cells != cells { options += ["-text", cells[0], "-values", Array(cells.dropFirst())] }
                if shown?.style.icon !== style.icon { options += ["-image", ImageOption(image: style.icon)] }
                if (shown?.style.look ?? .plain) != style.look {
                    options += ["-tags", style.look == .plain ? [] : [tag(for: style.look)]]
                }
                if shown == nil {
                    tk.run(words: [corePath, "insert", parent, "end", "-id", item] + options)
                } else if !options.isEmpty {
                    tk.run(words: [corePath, "item", item] + options)
                }
                showCellLooks(cellLooks, replacing: shown?.cellLooks, in: item)
                shownRows[item] = ShownRow(row: row, cells: cells, cellLooks: cellLooks, style: style)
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
            if let id = shownRows[item]?.row.id { itemNames[id] = nil }
            shownRows[item] = nil
            openItems.remove(item)
        }
        releaseUnusedTags()
        showOpenRows(Effect.untracked { openIDs.wrappedValue })
        showSelection(Effect.untracked { selection.wrappedValue })
    }

    /// Whether Tk can style single cells. That needs Tk 9.
    private static var canStyleCells: Bool { tclMajorVersion >= 9 }

    private func showCellLooks(_ looks: [RowStyle.Look], replacing old: [RowStyle.Look]?, in item: String) {
        guard let corePath, Self.canStyleCells else { return }
        for (index, look) in looks.enumerated() {
            let oldLook = old?[index] ?? .plain
            if look == oldLook { continue }
            let cells = TclValue.list([.list([.string(item), .string(columnName(index))])])
            if oldLook != .plain { tk.run(corePath, "tag", "cell", "remove", tag(for: oldLook), cells) }
            if look != .plain { tk.run(corePath, "tag", "cell", "add", tag(for: look), cells) }
        }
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
        let ids = Set(tkSelection.compactMap { shownRows[$0]?.row.id })
        if ids != selection.wrappedValue { selection.wrappedValue = ids }
    }

    private func activate(_ event: RawEvent) -> Bool {
        guard let corePath, !activationHandlers.isEmpty else { return false }
        let isClick = event.isButtonPress
        let item =
            isClick
            ? tk.run(corePath, "identify", "row", event.location.x, event.location.y).string
            : tk.run(corePath, "focus").string
        guard let row = shownRows[item]?.row else { return false }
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
        followRows()
    }

    override func tearDown() {
        rowsEffect?.pause()
        rowsEffect = nil
        itemNames = [:]
        shownRows = [:]
        openItems = []
        tags = [:]
        unusedTags = []
        super.tearDown()
    }
}

/// A column in a ``Table``.
@MainActor
public struct Column<Row> {
    let title: String
    let width: Int
    let alignment: HorizontalAlignment
    let content: @MainActor (Row) -> (text: String, look: RowStyle.Look)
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
        self.init(title, width, alignment) { (text($0), .plain) }
    }

    /// Creates a column with styled text.
    ///
    /// ```swift
    /// Column("Balance") { account in
    ///     var text = AttributedString(account.balance.formatted())
    ///     if account.balance < 0 { text.foregroundColor = .red }
    ///     return text
    /// }
    /// ```
    ///
    /// A cell has one color, background, and font. They come from the start of
    /// its text, and win over the ``Table/rowStyle(_:)``. This needs Tk 9.
    /// Earlier versions show plain text.
    ///
    /// - Parameters:
    ///   - title: The text at the top.
    ///   - width: The initial width, in pixels. Columns without a width share
    ///     the remaining space.
    ///   - alignment: How to align the text.
    ///   - text: Returns the text for a row.
    @_disfavoredOverload
    public init(
        _ title: String, width: Int? = nil, alignment: HorizontalAlignment = .leading,
        text: @escaping @MainActor (Row) -> AttributedString
    ) {
        self.init(title, width, alignment) { row in
            let text = text(row)
            let style = text.styledRuns(font: .body).first?.look.style
            return (
                text.plainText,
                RowStyle.Look(color: style?.color, background: style?.background, font: style?.font)
            )
        }
    }

    private init(
        _ title: String, _ width: Int?, _ alignment: HorizontalAlignment,
        content: @escaping @MainActor (Row) -> (text: String, look: RowStyle.Look)
    ) {
        self.title = title
        self.width = width ?? 160
        self.alignment = alignment
        self.content = content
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
