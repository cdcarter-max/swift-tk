import Testing

@testable import SwiftTk

@MainActor
@Suite(.serialized)
struct TableTests {
    struct Item: Identifiable, Equatable {
        let id: Int
        var name: String
        var children: [Item] = []
    }

    private func names(_ table: Table<Item>, below parent: String = "") -> [String] {
        table.tkRun("children", parent).list.map { table.tkRun("item", $0, "-text").string }
    }

    @Test func rowsFollowTheData() {
        @State var items = [Item(id: 1, name: "a"), Item(id: 2, name: "b"), Item(id: 3, name: "c")]
        @State var selection: Int? = 2
        let table = Table(items, selection: $selection) { Column("Name") { $0.name } }
        withWindow({ table }) { _ in
            #expect(names(table) == ["a", "b", "c"])
            let selected = table.tkRun("selection").list
            #expect(selected.count == 1)

            items = [Item(id: 4, name: "d"), Item(id: 2, name: "B"), Item(id: 1, name: "a")]
            settle()
            #expect(names(table) == ["d", "B", "a"])
            #expect(table.tkRun("selection").list == selected, "the selection sticks to its row")
            #expect(selection == 2)

            items.removeAll { $0.id == 2 }
            settle()
            #expect(selection == nil)

            _ = table.tkRun("selection", "set", table.tkRun("children", "").list[0])
            settle()
            #expect(selection == 4)
        }
    }

    @Test func columnsSort() {
        let items = [Item(id: 1, name: "b"), Item(id: 2, name: "c"), Item(id: 3, name: "a")]
        let table = Table(items) {
            Column("Name") { $0.name }.sorted { $0.name }
            Column("ID") { "\($0.id)" }
        }
        withWindow({ table }) { _ in
            let command = table.tkRun("heading", "#0", "-command").list
            table.tk.run(words: command)
            #expect(names(table) == ["a", "b", "c"])
            table.tk.run(words: command)
            #expect(names(table) == ["c", "b", "a"])
        }
    }

    @Test func outlinesMoveRowsBetweenParents() {
        let leaf = Item(id: 9, name: "leaf")
        @State var items = [Item(id: 1, name: "a", children: [leaf]), Item(id: 2, name: "b")]
        let table = Table(items, children: \.children) { Column("Name") { $0.name } }
        withWindow({ table }) { _ in
            #expect(names(table, below: table.tkRun("children", "").list[0]) == ["leaf"])
            items = [Item(id: 2, name: "b", children: [leaf])]
            settle()
            #expect(names(table) == ["b"])
            #expect(names(table, below: table.tkRun("children", "").list[0]) == ["leaf"])
        }
    }

    private func item(_ table: Table<Item>, _ name: String, below parent: String = "") -> String {
        table.tkRun("children", parent).list.first { table.tkRun("item", $0, "-text").string == name } ?? "missing"
    }

    @Test func rowStylesFollowState() {
        startTk
        @State var warning = 1
        let items = [Item(id: 1, name: "a"), Item(id: 2, name: "b")]
        let table = Table(items) { Column("Name") { $0.name } }
            .rowStyle { $0.id == warning ? RowStyle(color: .red, background: .yellow, font: .body.bold()) : RowStyle() }
        withWindow({ table }) { _ in
            let (a, b) = (item(table, "a"), item(table, "b"))
            let tag = table.tkRun("item", a, "-tags").string
            #expect(table.tkRun("tag", "configure", tag, "-foreground").string == "#ff3b30")
            #expect(table.tkRun("tag", "configure", tag, "-background").string == "#ffcc00")
            #expect(table.tkRun("item", b, "-tags").string == "")

            warning = 2
            settle()
            #expect(table.tkRun("item", a, "-tags").string == "")
            #expect(table.tkRun("item", b, "-tags").string == tag)
        }
    }

    @Test func unusedTagsAreReused() {
        startTk
        @State var shade = 0.0
        let table = Table([Item(id: 1, name: "a")]) { Column("Name") { $0.name } }
            .rowStyle { _ in shade < 1 ? RowStyle(color: Color(white: shade), font: .heading) : RowStyle(background: .red) }
        withWindow({ table }) { _ in
            for step in 1...20 {
                shade = Double(step) / 20
                settle()
            }
            #expect(table.tkRun("tag", "names").list.count <= 2)
            let tag = table.tkRun("item", item(table, "a"), "-tags").string
            #expect(table.tkRun("tag", "configure", tag, "-foreground").string == "")
            #expect(table.tkRun("tag", "configure", tag, "-font").string == "")
            #expect(table.tkRun("tag", "configure", tag, "-background").string == "#ff3b30")
        }
    }

    @Test func iconsStayWhileShown() async {
        startTk
        @State var showsIcon = true
        weak var icon: Image?
        let table = Table([Item(id: 1, name: "a")]) { Column("Name") { $0.name } }
        table.rowStyle { _ in
            guard showsIcon else { return RowStyle() }
            let image = Image(width: 4, height: 4) { _, _ in .red }
            icon = image
            return RowStyle(icon: image)
        }
        withWindow({ table }) { _ in
            let shown = table.tkRun("item", item(table, "a"), "-image").string
            #expect(icon != nil)
            #expect(table.tk.run("image", "names").list.contains(shown))
            showsIcon = false
            settle()
            #expect(table.tkRun("item", item(table, "a"), "-image").string == "")
            #expect(icon == nil)
        }
    }

    @Test func openRowsAreTwoWay() {
        let items = [
            Item(id: 1, name: "a", children: [Item(id: 2, name: "b", children: [Item(id: 3, name: "c")])]),
            Item(id: 4, name: "d"),
        ]
        @State var data = items
        @State var open: Set<Int> = [1]
        let table = Table(data, children: \.children, openRows: $open) { Column("Name") { $0.name } }
        let window = Window("Test") { table }
        withWindow(window) { _ in
            @MainActor func isOpen(_ name: String, below parent: String = "") -> Bool {
                // Tk's own code sets this to "true" rather than 1.
                ["1", "true"].contains(table.tkRun("item", item(table, name, below: parent), "-open").string)
            }
            #expect(isOpen("a"))
            #expect(!isOpen("b", below: item(table, "a")))

            // As if the user clicked the triangle.
            table.tk.run("ttk::treeview::Toggle", table.corePath!, item(table, "a"))
            settle()
            #expect(open == [])
            #expect(!isOpen("a"))
            table.tk.run("ttk::treeview::Toggle", table.corePath!, item(table, "a"))
            settle()
            #expect(open == [1])
            #expect(isOpen("a"))

            table.closeAll()
            #expect(open == [] && !isOpen("a"))
            table.openAll()
            #expect(open == [1, 2])
            #expect(isOpen("b", below: item(table, "a")))

            data = []
            settle()
            data = items
            settle()
            #expect(isOpen("a"))
            window.close()
            window.show()
            settle()
            #expect(isOpen("a"))

            open = []
            settle()
            #expect(!isOpen("a"))
            table.scroll(to: 3)
            settle()
            #expect(open == [1, 2])
        }
    }

    @Test func tablesTrackOpenRowsThemselves() {
        let items = [Item(id: 1, name: "a", children: [Item(id: 2, name: "b")])]
        let table = Table(items, children: \.children) { Column("Name") { $0.name } }
        table.openAll()
        withWindow({ table }) { _ in
            #expect(table.tkRun("item", item(table, "a"), "-open").bool)
            table.openRows.remove(1)
            #expect(!table.tkRun("item", item(table, "a"), "-open").bool)
        }
    }

    @Test func columnsFollowState() {
        @State var unit = "KB"
        let table = Table([Item(id: 1, name: "a")]) { Column("Size") { "\($0.id) \(unit)" } }
        withWindow({ table }) { _ in
            unit = "MB"
            settle()
            #expect(names(table) == ["1 MB"])
        }
    }
}
