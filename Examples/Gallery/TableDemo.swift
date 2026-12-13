import SwiftTk

struct Planet: Identifiable {
    let name: String
    let diameter: Int
    let moons: Int
    var id: String { name }

    static let all = [
        Planet(name: "Mercury", diameter: 4_879, moons: 0),
        Planet(name: "Venus", diameter: 12_104, moons: 0),
        Planet(name: "Earth", diameter: 12_756, moons: 1),
        Planet(name: "Mars", diameter: 6_792, moons: 2),
        Planet(name: "Jupiter", diameter: 142_984, moons: 95),
        Planet(name: "Saturn", diameter: 120_536, moons: 146),
        Planet(name: "Uranus", diameter: 51_118, moons: 28),
        Planet(name: "Neptune", diameter: 49_528, moons: 16),
    ]
}

struct TableDemo: Component {
    @State var search = ""
    @State var selection: Set<Planet.ID> = ["Earth"]

    var matches: [Planet] {
        search.isEmpty ? Planet.all : Planet.all.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: Widget {
        VStack(alignment: .leading) {
            HStack {
                Label("Search")
                TextField($search)
            }
            Table(matches, selection: $selection) {
                Column("Planet") { $0.name }
                    .sorted { $0.name }
                Column("Diameter", width: 130, alignment: .trailing) { "\($0.diameter.formatted()) km" }
                    .sorted { $0.diameter }
                Column("Moons", width: 80, alignment: .trailing) { "\($0.moons)" }
                    .sorted { $0.moons }
            }
            .onActivate { Dialog.alert($0.name, detail: "\($0.moons) known moons") }
            Label(selection.isEmpty ? "Nothing selected" : "Selected: \(selection.sorted().formatted())")
        }
    }
}

struct Folder: Identifiable {
    let name: String
    var contents: [Folder] = []
    var id: String { name }
}

struct OutlineDemo: Component {
    @State var selection: Folder.ID?
    @State var openRows: Set<Folder.ID> = ["Sources"]

    static let icon = Image(width: 20, height: 14) { x, y in
        guard x < 16 else { return nil }
        return y >= 3 || (y >= 1 && x < 7) ? (y == 4 ? .white : .blue) : nil
    }

    let folders = [
        Folder(
            name: "Sources",
            contents: [
                Folder(name: "SwiftTk", contents: [Folder(name: "Widgets"), Folder(name: "Canvas"), Folder(name: "Menus")]),
                Folder(name: "CTkBridge"),
            ]),
        Folder(name: "Tests", contents: [Folder(name: "SwiftTkTests")]),
        Folder(name: "Examples"),
    ]

    var body: Widget {
        let table = Table(
            folders, children: \.contents, openRows: $openRows, selection: $selection, showsHeader: false
        ) {
            Column("Folder") { $0.name }
        }
        .rowStyle { _ in RowStyle(icon: Self.icon) }
        return SplitView {
            table
            VStack {
                Label(selection ?? "Choose a folder", font: .title)
                HStack {
                    Button("Open All") { table.openAll() }
                    Button("Close All") { table.closeAll() }
                }
            }
            .expand()
        }
    }
}
