/// A widget with scroll bars of its own: a ``TextEditor`` or ``Table``.
///
/// Use a ``ScrollView`` to scroll other widgets.
@MainActor
public class ScrollingWidget: Widget {
    private let scrollBars: Axis.Set

    init(scrollBars: Axis.Set) {
        self.scrollBars = scrollBars
        super.init()
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { .both }

    /// Creates a frame around the core window and its scroll bars.
    override func createWindow(at path: String) -> String {
        let core = path + ".core"
        tk.run("ttk::frame", path)
        createCore(at: core)
        tk.run("grid", core, "-row", 0, "-column", 0, "-sticky", "nsew")
        tk.run("grid", "rowconfigure", path, 0, "-weight", 1)
        tk.run("grid", "columnconfigure", path, 0, "-weight", 1)
        if scrollBars.contains(.vertical) {
            addScrollBar(at: path + ".vertical", for: core, axis: .vertical)
            tk.run("grid", path + ".vertical", "-row", 0, "-column", 1, "-sticky", "ns")
        }
        if scrollBars.contains(.horizontal) {
            addScrollBar(at: path + ".horizontal", for: core, axis: .horizontal)
            tk.run("grid", path + ".horizontal", "-row", 1, "-column", 0, "-sticky", "ew")
        }
        return core
    }

    private func addScrollBar(at path: String, for core: String, axis: Axis) {
        let view = axis == .vertical ? "yview" : "xview"
        let scrollCommand = axis == .vertical ? "-yscrollcommand" : "-xscrollcommand"
        tk.run("ttk::scrollbar", path, "-orient", axis.tkName, "-command", [core, view])
        tk.run(core, "configure", scrollCommand, [path, "set"])
    }
}
