import SwiftTk

struct RichTextDemo: Component {
    private struct Item: Identifiable {
        let id: String
        let change: Double
    }

    private let items = [
        Item(id: "Apples", change: 0.042), Item(id: "Pears", change: -0.017), Item(id: "Plums", change: 0.005),
    ]

    @State var notes = welcome
    @State var price = 1234.5
    @State var date = Date()
    @AppStorage("gallery.name") var name = ""

    private static var welcome: AttributedString {
        var text = AttributedString("Select some text and use the buttons, or visit swift.org.")
        if let range = text.range(of: "Select") { text[range].isBold = true }
        if let range = text.range(of: "swift.org") { text[range].link = URL(string: "https://swift.org") }
        return text
    }

    private var summary: AttributedString {
        var count = AttributedString("\(notes.characters.count)")
        count.font = .title
        count.foregroundColor = .accent
        var styles = AttributedString("\(notes.runs.count) styles")
        styles.isItalic = true
        return count + AttributedString(" characters in ") + styles
    }

    var body: Widget {
        let editor = TextEditor($notes, lines: 6)

        func change(_ body: @MainActor (inout AttributedSubstring) -> Void) {
            guard let selection = editor.selectedRange, let range = Range(selection, in: notes) else { return }
            body(&notes[range])
        }

        return VStack(alignment: .leading) {
            HStack {
                Button("Bold") { change { $0.isBold = $0.isBold == true ? nil : true } }
                Button("Italic") { change { $0.isItalic = $0.isItalic == true ? nil : true } }
                Button("Red") { change { $0.foregroundColor = $0.foregroundColor == .red ? nil : .red } }
            }
            editor
            Label(summary)
            Table(items, lines: 3) {
                Column("Fruit") { $0.id }
                Column("Change", alignment: .trailing) { item -> AttributedString in
                    var text = AttributedString(item.change.formatted(.percent.precision(.fractionLength(1))))
                    text.foregroundColor = item.change < 0 ? .red : .green
                    return text
                }
            }
            Grid {
                GridRow {
                    Label("Price")
                    TextField(value: $price, format: .currency(code: "EUR"))
                }
                GridRow {
                    Label("Date")
                    TextField(value: $date, format: Date.FormatStyle(date: .numeric, time: .omitted))
                }
                GridRow {
                    Label("Name, kept until next time")
                    TextField($name)
                }
            }
        }
    }
}
