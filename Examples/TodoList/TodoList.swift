import SwiftTk

struct Todo: Identifiable {
    let id = UUID()
    var title: String
    var isDone = false
}

enum Filter: String, CaseIterable {
    case all = "All", active = "Active", done = "Done"

    func includes(_ todo: Todo) -> Bool {
        switch self {
        case .all: true
        case .active: !todo.isDone
        case .done: todo.isDone
        }
    }
}

@main
struct TodoList: App {
    @State var todos = [
        Todo(title: "Learn Swift", isDone: true),
        Todo(title: "Try SwiftTk"),
        Todo(title: "Build something great"),
    ]
    @State var newTitle = ""
    @State var filter = Filter.all

    var body: Window {
        Window("To Do", width: 420, height: 460) {
            HStack {
                TextField($newTitle).onSubmit(add)
                Button("Add", action: add)
                    .disabled(newTitle.isEmpty)
            }
            RadioGroup(selection: $filter, options: Filter.allCases, axis: .horizontal) { $0.rawValue }

            // The list is updated when `todos` or `filter` changes.
            ScrollView(alignment: .leading, spacing: 4) {
                for todo in todos where filter.includes(todo) {
                    TodoRow(todo: binding(to: todo)) { todos.removeAll { $0.id == todo.id } }
                }
            }
            Label("\(todos.count { !$0.isDone }) left", font: .caption, color: .secondaryText)
        }
    }

    func add() {
        guard !newTitle.isEmpty else { return }
        todos.append(Todo(title: newTitle))
        newTitle = ""
    }

    /// Returns a binding to the item with the given ID.
    func binding(to todo: Todo) -> Binding<Todo> {
        Binding(
            get: { todos.first { $0.id == todo.id } ?? todo },
            set: { newValue in
                if let index = todos.firstIndex(where: { $0.id == todo.id }) { todos[index] = newValue }
            }
        )
    }
}

/// A row that displays one item.
struct TodoRow: Component {
    @Binding var todo: Todo
    let remove: @MainActor () -> Void

    var body: Widget {
        HStack {
            Checkbox(todo.title, isOn: $todo.isDone)
            Spacer()
            Button("✕", style: .toolbar, action: remove)
        }
    }
}
