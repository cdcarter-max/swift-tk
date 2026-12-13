/// The positions of a container's children in a Tk grid.
struct GridPlan {
    struct Cell {
        let widget: Widget
        let row: Int
        let column: Int
        var gapBefore = (x: 0, y: 0)
        /// The alignment to use if the widget doesn't specify one.
        var horizontal: HorizontalAlignment
        var vertical: VerticalAlignment
    }

    /// A row or column.
    private struct Track {
        var stretches = false
        var minimum = 0
    }

    private var rows: [Track] = []
    private var columns: [Track] = []
    private(set) var cells: [Cell] = []

    @MainActor
    mutating func place(_ cell: Cell, expansion: Axis.Set) {
        cells.append(cell)
        let layout = cell.widget.layout
        let lastColumn = cell.column + layout.columnSpan - 1
        while rows.count <= cell.row { rows.append(Track()) }
        while columns.count <= lastColumn { columns.append(Track()) }

        if expansion.contains(.vertical) { rows[cell.row].stretches = true }
        rows[cell.row].minimum = max(rows[cell.row].minimum, layout.minHeight)
        if layout.columnSpan == 1 {
            if expansion.contains(.horizontal) { columns[cell.column].stretches = true }
            columns[cell.column].minimum = max(columns[cell.column].minimum, layout.minWidth)
        }
    }

    mutating func stretchRow(_ row: Int) { if rows.indices.contains(row) { rows[row].stretches = true } }
    mutating func stretchColumn(_ column: Int) { if columns.indices.contains(column) { columns[column].stretches = true } }

    /// Applies the plan to the window `master`, replacing the current layout.
    @MainActor
    func apply(in master: String, along axis: Axis?) {
        let tk = Runtime.shared.interpreter
        for (kind, tracks, axisSize) in [("rowconfigure", rows, 1), ("columnconfigure", columns, 0)] {
            let previous = Int(tk.run("grid", "size", master).list[axisSize]) ?? 0
            for index in 0..<max(previous, tracks.count) {
                let track = tracks.indices.contains(index) ? tracks[index] : Track()
                tk.run("grid", kind, master, index, "-weight", track.stretches, "-minsize", track.minimum)
            }
        }
        for cell in cells {
            guard let path = cell.widget.path else { continue }
            let layout = cell.widget.layout
            let insets = layout.padding
            tk.run(
                "grid", "configure", path, "-in", master,
                "-row", cell.row, "-column", cell.column, "-columnspan", layout.columnSpan,
                "-padx", [insets.leading + cell.gapBefore.x, insets.trailing],
                "-pady", [insets.top + cell.gapBefore.y, insets.bottom],
                "-sticky", sticky(for: cell, expansion: cell.widget.expansion(along: axis))
            )
        }
    }

    @MainActor
    private func sticky(for cell: Cell, expansion: Axis.Set) -> String {
        let layout = cell.widget.layout
        let horizontal =
            if expansion.contains(.horizontal) { "ew" } else {
                switch layout.horizontalAlignment ?? cell.horizontal {
                case .leading: "w"
                case .center: ""
                case .trailing: "e"
                }
            }
        let vertical =
            if expansion.contains(.vertical) { "ns" } else {
                switch layout.verticalAlignment ?? cell.vertical {
                case .top: "n"
                case .center: ""
                case .bottom: "s"
                }
            }
        return horizontal + vertical
    }
}
