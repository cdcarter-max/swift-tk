import Testing

@testable import SwiftTk

@MainActor
@Suite(.serialized)
struct AttributedStringTests {
    private static let web = URL(string: "https://swift.org")!

    /// The text under each tag that SwiftTk added for attributes.
    private func looks(_ widget: Widget) -> [String: String] {
        var looks: [String: String] = [:]
        for tag in widget.tkRun("tag", "names").list where tag.hasPrefix("swifttk_look") {
            let bounds = widget.tkRun("tag", "ranges", tag).list
            let parts = stride(from: 0, to: bounds.count - 1, by: 2).map {
                widget.tkRun("get", bounds[$0], bounds[$0 + 1]).string
            }
            looks[parts.joined(separator: "|")] = tag
        }
        return looks
    }

    private func tagOption(_ widget: Widget, _ tag: String?, _ option: String) -> String {
        widget.tkRun("tag", "cget", tag ?? "", option).string
    }

    private func styled(_ text: String, _ part: String, _ change: (inout AttributedSubstring) -> Void) -> AttributedString {
        var result = AttributedString(text)
        change(&result[result.range(of: part)!])
        return result
    }

    private func opened(_ body: () -> Void) -> [URL] {
        var urls: [URL] = []
        let previous = Desktop.opener
        Desktop.opener = { urls.append($0); return true }
        defer { Desktop.opener = previous }
        body()
        return urls
    }

    /// Clicks the first character of some text.
    private func click(_ widget: Widget, _ index: String) {
        let box = widget.tkRun("bbox", index).doubles
        let (x, y) = (Int(box[0]) + 2, Int(box[1]) + 2)
        widget.sendEvent("<Motion>", "-x", x, "-y", y)
        widget.sendEvent("<ButtonPress-1>", "-x", x, "-y", y)
        widget.sendEvent("<ButtonRelease-1>", "-x", x, "-y", y)
    }

    // MARK: Attributes

    @Test func attributesBecomeStyles() {
        startTk
        var text = AttributedString("x")
        text.textStyle = TextStyle(color: .blue, isUnderlined: true, indent: 10)
        text.foregroundColor = .red
        text.isItalic = true
        let look = text.styledRuns(font: .text)[0].look
        #expect(look == .init(style: TextStyle(color: .red, font: .text.italic(), isUnderlined: true, indent: 10)))

        var link = AttributedString("x")
        link.link = Self.web
        #expect(link.styledRuns(font: .text)[0].look == .init(style: .link, link: Self.web))
        link.isUnderlined = false
        link.foregroundColor = .green
        #expect(link.styledRuns(font: .text)[0].look.style == TextStyle(color: .green))
    }

    #if canImport(Darwin)
    @Test func markdownIsShown() throws {
        startTk
        let text = try AttributedString(markdown: "a **b** *c* `d` ~~e~~ [f](https://swift.org)")
        let runs = text.styledRuns(font: .body.size(20))
        let looks = Dictionary(runs.map { ($0.text, $0.look) }) { first, _ in first }
        #expect(looks["b"]?.style.font == .body.size(20).bold())
        #expect(looks["c"]?.style.font == .body.size(20).italic())
        #expect(looks["d"]?.style.font == .monospaced.size(20))
        #expect(looks["e"]?.style.isStruckThrough == true)
        #expect(looks["f"]?.link == Self.web)
    }
    #endif

    @Test func editsKeepAttributes() {
        func edit(_ text: AttributedString, _ new: String, cursor: Int?) -> [String] {
            var text = text
            text.updateText(to: new, cursor: cursor)
            #expect(text.plainText == new)
            return text.runs.filter { $0.isBold == true || $0.link != nil }.map { String(text[$0.range].characters) }
        }
        let bold = styled("one two three", "two") { $0.isBold = true }
        #expect(edit(bold, "one twoo three", cursor: 8) == ["twoo"])
        #expect(edit(bold, "one xtwo three", cursor: 5) == ["two"])
        #expect(edit(bold, "one to three", cursor: 5) == ["to"])
        #expect(edit(bold, "one 🎉 three", cursor: 5) == ["🎉"])
        #expect(edit(bold, "two three", cursor: 0) == ["two"])
        #expect(edit(bold, "", cursor: 0) == [])
        #expect(edit(AttributedString(""), "new", cursor: 3) == [])

        // Only the cursor tells which "a" is new.
        let letters = styled("ba", "b") { $0.isBold = true }
        #expect(edit(letters, "baa", cursor: 2) == ["ba"])
        #expect(edit(letters, "baa", cursor: 3) == ["b"])

        let link = styled("see here", "here") { $0.link = Self.web }
        #expect(edit(link, "see here!", cursor: 9) == ["here"])
        #expect(edit(link, "see heere", cursor: 7) == ["heere"])
    }

    // MARK: Editor

    @Test func editorsEditAttributedText() {
        @State var text = styled("🎉 one two", "two") { $0.isBold = true }
        let editor = TextEditor($text)
        withWindow({ editor }) { _ in
            #expect(editor.text == "🎉 one two")
            #expect(looks(editor).keys.sorted() == ["two"])

            // Changing only attributes leaves the cursor and undo alone.
            editor.selectedRange = editor.text.range(of: "one")
            let range = Range(editor.selectedRange!, in: text)!
            text[range].foregroundColor = .red
            settle()
            #expect(editor.selectedText == "one")
            #expect(looks(editor).keys.sorted() == ["one", "two"])
            #expect(tagOption(editor, looks(editor)["one"], "-foreground") == Color.red.tclValue.description)

            // Typing at the end of a style continues it.
            editor.insertionPoint = editor.text.endIndex
            _ = editor.tkRun("insert", "insert", "x")
            settle()
            #expect(text.plainText == "🎉 one twox")
            #expect(text[text.range(of: "twox")!].isBold == true)
            #expect(looks(editor).keys.sorted() == ["one", "twox"])

            _ = editor.tkRun("edit", "undo")
            settle()
            #expect(text.plainText == "🎉 one two")
            #expect(looks(editor).keys.sorted() == ["one", "two"])

            text = styled("new", "ew") { $0.isItalic = true }
            settle()
            #expect(editor.tkRun("get", "1.0", "end-1c").string == "new")
            #expect(looks(editor).keys.sorted() == ["ew"])
        }
    }

    @Test func editorFontIsTheBase() {
        @State var text = styled("a b", "b") { $0.isBold = true }
        let editor = TextEditor($text)
        withWindow({ editor }) { _ in
            editor.font = .text.size(31)
            #expect(tagOption(editor, looks(editor)["b"], "-font").contains("31"))
        }
    }

    @Test func styledTextCanBeInserted() {
        let new = styled("a b", "b") { $0.foregroundColor = .red }
        @State var rich = styled("12", "12") { $0.isBold = true }
        @State var plain = "12"
        let editors = [TextEditor($rich), TextEditor($plain)]
        for editor in editors { editor.insertionPoint = editor.text.index(after: editor.text.startIndex) }
        withWindow({ editors[0]; editors[1] }) { _ in
            for editor in editors { editor.insert(new) }
            settle()
            #expect(rich.plainText == "1a b2")
            #expect(plain == "1a b2")
            #expect(looks(editors[0]).keys.sorted() == ["1|2", "b"])
            let marks = editors[1].tkRun("tag", "names").list.filter { $0.hasPrefix("swifttk_mark") }
            #expect(marks.count == 1)
            #expect(editors[1].tkRun("get", marks[0] + ".first", marks[0] + ".last").string == "b")
        }
    }

    @Test func attributesReturnWithTheEditor() {
        @State var text = styled("one two", "two") { $0.isBold = true }
        @State var isShown = true
        let editor = TextEditor($text)
        withWindow({ Label("x"); if isShown { editor } }) { _ in
            isShown = false
            settle()
            editor.insertionPoint = editor.text.endIndex
            editor.insert("!")
            editor.insert(styled("ab", "b") { $0.foregroundColor = .red })
            isShown = true
            settle()
            #expect(text.plainText == "one two!ab")
            #expect(looks(editor).keys.sorted() == ["b", "two!"])
        }
    }

    @Test func attributedEditorsAreReleased() {
        weak var editor: TextEditor?
        do {
            @State var text = styled("a b", "b") { $0.link = Self.web }
            let strong = TextEditor($text)
            editor = strong
            withWindow({ strong }) { _ in }
        }
        #expect(editor == nil)
    }

    @Test func linksOpen() {
        @State var text = styled("here", "here") { $0.link = Self.web }
        let editor = TextEditor($text)
        let label = Label(text)
        withWindow({ editor; label }) { _ in
            #expect(opened { click(editor, "1.0"); click(label, "1.0") } == [Self.web, Self.web])

            text.link = URL(string: "file:///bin/sh")
            settle()
            #expect(opened { click(editor, "1.0"); click(label, "1.0") } == [], "only web and email links open")

            var received: [URL] = []
            editor.onOpenLink { received.append($0) }
            label.onOpenLink { received.append($0) }
            #expect(opened { click(editor, "1.0"); click(label, "1.0") } == [])
            #expect(received.count == 2)
            label.isEnabled = false
            click(label, "1.0")
            #expect(received.count == 2)
        }
    }

    // MARK: Labels

    @Test func labelsShowStyledText() {
        @State var count = 1
        let label = Label(styled("\(count) items", "items") { $0.isBold = true })
        withWindow({ label }) { _ in
            #expect(label.text == "1 items")
            #expect(looks(label).keys.sorted() == ["1 ", "items"])
            let oneLine = label.tk.run("winfo", "height", label.path!).int
            #expect(abs(Double(oneLine) - Font.body.lineHeight) < 8)

            count = 20
            settle()
            #expect(label.tkRun("get", "1.0", "end-1c").string == "20 items")
            let width = label.tk.run("winfo", "width", label.path!).double
            #expect(width >= Font.body.width(of: "20 ") + Font.body.bold().width(of: "items"))
            #expect(label.tkRun("xview").doubles == [0, 1], "everything fits")

            label.wrapWidth = 30
            settle()
            #expect(label.tk.run("winfo", "width", label.path!).int <= 30)
            #expect(label.tk.run("winfo", "height", label.path!).int >= 2 * oneLine - 2)
            #expect(label.tkRun("yview").doubles == [0, 1])
        }
    }

    @Test func labelsSwitchBetweenKindsOfText() {
        let label = Label("plain")
        let other = Label("other")
        var clicks = 0
        label.on(.click) { _ in clicks += 1 }
        withWindow({ label; other }) { _ in
            #expect(label.tkRun("cget", "-text").string == "plain")
            label.attributedText = styled("styled", "led") { $0.foregroundColor = .red }
            settle()
            #expect(label.tk.run("winfo", "class", label.corePath!).string == "Text")
            #expect(looks(label).keys.contains("led"))
            label.sendEvent("<ButtonPress-1>", "-x", 1, "-y", 1)
            #expect(clicks == 1)
            let y = { (label: Label) in label.tk.run("winfo", "y", label.path!).int }
            #expect(y(label) < y(other))

            label.text = "plain again"
            settle()
            #expect(label.tk.run("winfo", "class", label.corePath!).string == "TLabel")
            #expect(label.tkRun("cget", "-text").string == "plain again")
            #expect(label.attributedText == AttributedString("plain again"))
        }
    }

    @Test func literalsMakePlainLabels() {
        let count = 3
        let labels = [Label("a"), Label("\(count)")]
        withWindow({ labels[0]; labels[1] }) { _ in
            for label in labels { #expect(label.tk.run("winfo", "class", label.corePath!).string == "TLabel") }
        }
    }

    // MARK: Tables

    @Test func cellsHaveStyles() {
        struct Account: Identifiable { let id: String, balance: Int }
        @State var accounts = [Account(id: "a", balance: -1), Account(id: "b", balance: 1)]
        let table = Table(accounts) {
            Column("Name") { $0.id }
            Column("Balance") { account -> AttributedString in
                var text = AttributedString("\(account.balance)")
                if account.balance < 0 { text.foregroundColor = .red }
                return text
            }
        }
        withWindow({ table }) { _ in
            @MainActor func redCells() -> [String] {
                var cells: [String] = []
                let red = Color.red.tclValue.description
                for tag in table.tkRun("tag", "names").list
                where table.tkRun("tag", "configure", tag, "-foreground").string == red {
                    cells += table.tkRun("tag", "cell", "has", tag).list
                }
                return cells
            }
            let rows = table.tkRun("children", "").list
            #expect(table.tkRun("set", rows[0], "c1").string == "-1")
            guard tclMajorVersion >= 9 else { return }
            #expect(redCells() == ["\(rows[0]) c1"])
            accounts = [Account(id: "a", balance: 5), Account(id: "b", balance: -5)]
            settle()
            #expect(redCells() == ["\(rows[1]) c1"])
        }
    }
}

extension TclValue {
    fileprivate var description: String { if case .string(let text) = self { text } else { "" } }
}
