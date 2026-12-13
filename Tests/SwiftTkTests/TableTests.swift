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
}
