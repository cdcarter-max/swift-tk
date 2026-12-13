import Testing

@testable import SwiftTk

@MainActor
@Suite(.serialized)
struct TextEditorTests {
    /// A flag, a family, a combining accent, and text on both sides.
    private static let emoji = "a🎉b\n🇳🇱 e\u{301} 👩‍👩‍👧 end"

    private func tags(_ editor: TextEditor, at index: String) -> [String] {
        editor.tkRun("tag", "names", index).list.filter { $0 != "sel" }
    }

    /// The text under the only tag that isn't the selection.
    private func taggedText(_ editor: TextEditor) -> [String] {
        editor.tkRun("tag", "names").list.filter { $0 != "sel" }.map { tag in
            let bounds = editor.tkRun("tag", "ranges", tag).list
            return bounds.count == 2 ? editor.tkRun("get", bounds[0], bounds[1]).string : "\(bounds)"
        }
    }

    private func type(_ editor: TextEditor, _ text: String) {
        _ = editor.tkRun("insert", "insert", text)
        settle()
    }

    private func focus(_ editor: TextEditor) {
        editor.tk.run("focus", "-force", editor.corePath!)
        settle()
    }

    // MARK: Cursor and selection

    @Test func positionsSurviveEmoji() {
        @State var text = Self.emoji
        let editor = TextEditor($text)
        withWindow({ editor }) { _ in
            for position in Array(text.indices) + [text.endIndex] {
                editor.insertionPoint = position
                #expect(editor.insertionPoint == position)
                #expect(editor.tkRun("get", "1.0", "insert").string == String(text[..<position]))
                #expect(editor.selectedRange == nil)
            }
            for word in ["🎉", "🇳🇱", "e\u{301}", "👩‍👩‍👧", "b\n🇳🇱"] {
                let range = text.range(of: word)!
                editor.selectedRange = range
                #expect(editor.selectedRange == range)
                #expect(editor.selectedText == word)
                #expect(editor.tkRun("get", "sel.first", "sel.last").string == word)
                #expect(editor.insertionPoint == range.upperBound)
            }
            editor.selectedRange = nil
            #expect(editor.selectedRange == nil)
            #expect(editor.insertionPoint == text.range(of: "b\n🇳🇱")!.upperBound, "the cursor stays")
        }
    }

    @Test func positionsFromOtherTextAreLimited() {
        @State var text = "héllo"
        let editor = TextEditor($text)
        let long = String(repeating: "🎉", count: 50)
        withWindow({ editor }) { _ in
            editor.insertionPoint = long.endIndex
            #expect(editor.insertionPoint == text.endIndex)
            editor.selectedRange = long.startIndex..<long.endIndex
            #expect(editor.selectedText == text)
            // This one is in the middle of the é.
            editor.insertionPoint = "ab".endIndex
            #expect(editor.insertionPoint == text.index(after: text.startIndex))
            editor.apply(TextStyle(color: .red), to: long.startIndex..<long.endIndex)
            editor.scroll(to: long.endIndex)
            // Tk's own Select All includes its final newline.
            _ = editor.tkRun("tag", "add", "sel", "1.0", "end")
            #expect(editor.selectedText == text)
            text = ""
            #expect(editor.insertionPoint == text.startIndex)
            editor.selectAll()
            #expect(editor.selectedRange == nil)
        }
    }

    /// The editor must not mix positions in new text with what Tk still shows.
    @Test func changesApplyBeforePositionsAreUsed() {
        @State var text = "short"
        let editor = TextEditor($text)
        withWindow({ editor }) { _ in
            text = "a much longer text"
            let range = text.range(of: "longer")!
            editor.selectedRange = range
            editor.apply(TextStyle(color: .red), to: range)
            settle()
            #expect(editor.selectedText == "longer")
            #expect(taggedText(editor) == ["longer"])

            _ = editor.tkRun("insert", "1.0", "🎉")  // Tk hasn't told us about this yet.
            #expect(editor.selectedText == "longer")
            #expect(text == "🎉a much longer text")
        }
    }

    @Test func cursorMovesAreReported() {
        @State var text = "one two"
        let editor = TextEditor($text)
        let label = Label(editor.selectedText)
        var reports: [String.Index] = []
        editor.onSelectionChange { reports.append($0.insertionPoint) }
        withWindow({ editor; label }) { _ in
            #expect(reports == [])
            focus(editor)
            editor.sendEvent("<KeyPress>", "-keysym", "Right")
            #expect(reports == [text.index(after: text.startIndex)])
            editor.sendEvent("<KeyPress>", "-keysym", "Right", "-state", 1)
            #expect(editor.selectedText == "n")
            #expect(label.text == "n")
            #expect(reports.count == 2)

            editor.selectedRange = text.range(of: "two")
            settle()
            #expect(label.text == "two")
            #expect(reports.count == 3)
            editor.sendEvent("<KeyPress>", "-keysym", "Left", "-state", 1)
            #expect(editor.selectedText == "tw", "Shift-arrow extends from the start")

            editor.sendEvent("<KeyPress>", "-keysym", "x")
            #expect(text == "one xo")
            #expect(label.text == "")
        }
    }

    @Test func insertingReplacesTheSelection() {
        @State var text = "one two"
        let editor = TextEditor($text)
        editor.selectedRange = text.range(of: "one")
        editor.apply(TextStyle(color: .red), to: text.range(of: "two")!)
        editor.insert("1 🎉")
        #expect(text == "1 🎉 two")
        withWindow({ editor }) { _ in
            #expect(taggedText(editor) == ["two"])
            type(editor, "!")
            #expect(text == "1 🎉! two")
            editor.selectAll()
            editor.insert("x")
            #expect(text == "x")
        }
    }

    @Test func scrollingShowsThePosition() {
        @State var text = (1...200).map { "line \($0)" }.joined(separator: "\n")
        let editor = TextEditor($text, lines: 5)
        withWindow({ editor }) { _ in
            let range = text.range(of: "line 150")!
            #expect(editor.tkRun("bbox", "150.0").list.isEmpty)
            editor.scroll(to: range)
            settle()
            #expect(!editor.tkRun("bbox", "150.0").list.isEmpty)
            editor.scroll(to: text.startIndex)
            settle()
            #expect(!editor.tkRun("bbox", "1.0").list.isEmpty)
        }
    }

    // MARK: Styles and links

    @Test func stylesReachTk() {
        @State var text = "some text"
        let editor = TextEditor($text)
        let style = TextStyle(
            color: .red, isStruckThrough: true, baselineOffset: 4, alignment: .center, indent: 20,
            firstLineIndent: 30, trailingIndent: 10, lineSpacing: 2, spacingBefore: 5, paragraphSpacing: 6)
        withWindow({ editor }) { _ in
            editor.apply(style, to: text.startIndex..<text.endIndex)
            let tag = tags(editor, at: "1.0")[0]
            let expected = [
                "-overstrike": "1", "-offset": "4", "-justify": "center", "-lmargin1": "30", "-lmargin2": "20",
                "-rmargin": "10", "-spacing1": "5", "-spacing2": "2", "-spacing3": "6", "-underline": "",
            ]
            for (option, value) in expected {
                #expect(editor.tkRun("tag", "cget", tag, option).string == value, "\(option)")
            }
            editor.clearStyles()
            #expect(tags(editor, at: "1.0").isEmpty)
        }
    }

    @Test func linksRespond() {
        @State var text = "see the manual for more"
        var clicks = 0
        var entered: [CGPoint] = []
        @State var isAllowed = true
        let editor = TextEditor($text).enabled(isAllowed)
        editor.isEditable = false
        let range = text.range(of: "the manual")!
        editor.addLink(range) { clicks += 1 }
        editor.on(.enter, in: range) { entered.append($0.location) }
        withWindow({ editor }) { _ in
            @MainActor func point(_ index: String) -> (x: Int, y: Int) {
                let box = editor.tkRun("bbox", index).doubles
                return (Int(box[0] + box[2] / 2), Int(box[1] + box[3] / 2))
            }
            @MainActor func click(_ index: String) {
                let (x, y) = point(index)
                editor.sendEvent("<Motion>", "-x", x, "-y", y)
                editor.sendEvent("<Button-1>", "-x", x, "-y", y)
                editor.sendEvent("<ButtonRelease-1>", "-x", x, "-y", y)
            }
            click("1.0")
            #expect(clicks == 0)
            #expect(editor.tkOption("-cursor") == "xterm")
            click("1.6")
            #expect(clicks == 1)
            #expect(entered.count == 1)
            #expect(editor.tkOption("-cursor") == "hand2")
            click("1.0")
            #expect(editor.tkOption("-cursor") == "xterm")

            isAllowed = false
            settle()
            click("1.6")
            #expect(clicks == 1)
            isAllowed = true
            settle()
            editor.clearStyles()
            click("1.6")
            #expect(clicks == 2, "links aren't styles")
            editor.clearLinks()
            #expect(editor.tkOption("-cursor") == "xterm")
            click("1.6")
            #expect(clicks == 2)
        }
    }

    // MARK: Widgets and images

    private func makeImage() -> Image { Image(width: 4, height: 4) { _, _ in .red } }

    @Test func embeddedObjectsDoNotShiftPositions() {
        startTk
        @State var text = Self.emoji
        let editor = TextEditor($text)
        let image = makeImage()
        withWindow({ editor }) { _ in
            let button = Button("x") {}
            editor.embed(image, at: text.startIndex)
            editor.embed(button, at: text.startIndex)
            editor.embed(image, at: text.range(of: "🎉")!.upperBound)
            editor.embed(image, at: text.range(of: "🇳🇱")!.lowerBound)
            editor.embed(image, at: text.endIndex)
            settle()
            #expect(text == Self.emoji)
            for position in Array(text.indices) + [text.endIndex] {
                editor.insertionPoint = position
                #expect(editor.insertionPoint == position)
                #expect(editor.tkRun("get", "1.0", "insert").string == String(text[..<position]))
            }
            for word in ["🎉", "b", "🇳🇱", "👩‍👩‍👧"] {
                editor.selectedRange = text.range(of: word)
                #expect(editor.selectedText == word)
                editor.apply(TextStyle(color: .red), to: text.range(of: word)!)
                #expect(taggedText(editor) == [word])
                editor.clearStyles()
            }
            // New text goes after an object at the end.
            editor.insertionPoint = text.endIndex
            type(editor, "!")
            #expect(text == Self.emoji + "!")
            #expect(editor.tkRun("dump", "-image", "end-2c").list.isEmpty)

            editor.remove(image)
            #expect(editor.tkRun("dump", "-image", "1.0", "end").list.isEmpty)
            #expect(button.isRealized)
            editor.remove(button)
            #expect(!button.isRealized)
            #expect(text == Self.emoji + "!")
        }
    }

    @Test func undoingNextToAnEmbeddedObjectIsSafe() {
        startTk
        @State var text = "abc"
        let editor = TextEditor($text)
        let image = makeImage()
        withWindow({ editor }) { _ in
            editor.insertionPoint = text.endIndex
            type(editor, "def")
            editor.embed(image, at: text.startIndex)
            _ = try? editor.tk.attempt(editor.corePath!, "edit", "undo")
            settle()
            #expect(text == "abcdef")
            editor.insertionPoint = text.endIndex
            type(editor, "g")
            _ = editor.tkRun("edit", "undo")
            settle()
            #expect(text == "abcdef")
        }
    }

    @Test func embeddedWidgetsWork() {
        @State var text = "run me"
        @State var count = 0
        @State var isAllowed = true
        let editor = TextEditor($text).enabled(isAllowed)
        let button = Button("Count: \(count)") { count += 1 }
        withWindow({ editor }) { window in
            editor.embed(button, at: text.endIndex)
            settle()
            #expect(button.window === window)
            _ = button.tkRun("invoke")
            settle()
            #expect(button.tkOption("-text") == "Count: 1")
            isAllowed = false
            settle()
            _ = button.tkRun("invoke")
            #expect(count == 1)
            isAllowed = true
            settle()

            // The user deletes it.
            focus(editor)
            editor.insertionPoint = text.endIndex
            editor.sendEvent("<KeyPress>", "-keysym", "BackSpace")
            #expect(text == "run me")
            #expect(!button.isRealized)
            count = 5
            settle()

            editor.embed(button, at: text.range(of: "me")!.lowerBound)
            editor.insertionPoint = text.startIndex
            for _ in 1...3 { editor.sendEvent("<KeyPress>", "-keysym", "Delete") }
            #expect(button.isRealized)
            #expect(text == " me")
            editor.insertionPoint = text.startIndex
            editor.insert("🇳🇱")
            editor.sendEvent("<KeyPress>", "-keysym", "BackSpace")
            #expect(text == " me")
            editor.sendEvent("<KeyPress>", "-keysym", "Delete")
            #expect(text == "me")
            #expect(button.isRealized)
            editor.sendEvent("<KeyPress>", "-keysym", "Delete")
            #expect(!button.isRealized)
            #expect(text == "me")

            // It can be used again, until the text is replaced.
            editor.embed(button, at: text.startIndex)
            settle()
            #expect(button.tkOption("-text") == "Count: 5")
            text = "something else"
            settle()
            #expect(!button.isRealized)
            #expect(editor.tkRun("get", "1.0", "end-1c").string == text)
        }
    }

    @Test func embeddedWidgetsCanMoveElsewhere() {
        @State var text = "text"
        @State var isOutside = false
        let label = Label("x")
        let editor = TextEditor($text)
        editor.embed(label)
        withWindow({ editor; if isOutside { label } }) { window in
            #expect(label.isRealized)
            isOutside = true
            settle()
            #expect(label.isRealized)
            #expect(label.parent !== editor)
            text = "other"
            settle()
            #expect(label.isRealized)
        }
    }

    @Test func everythingReturnsWhenTheEditorDoes() {
        startTk
        @State var text = Self.emoji
        @State var isShown = true
        let editor = TextEditor($text)
        let image = makeImage()
        let label = Label("embedded")
        editor.embed(image, at: text.range(of: "b")!.lowerBound)
        editor.embed(label, at: text.range(of: "b")!.lowerBound)
        editor.apply(TextStyle(color: .red), to: text.range(of: "end")!)
        editor.selectedRange = text.range(of: "🇳🇱")
        withWindow({ Label("x"); if isShown { editor } }) { _ in
            #expect(editor.selectedText == "🇳🇱")
            #expect(taggedText(editor) == ["end"])
            editor.insertionPoint = text.startIndex
            type(editor, "🎉🎉 ")
            let objects = editor.tkRun("dump", "-image", "-window", "1.0", "end").list
            #expect(objects.count == 6)
            editor.selectedRange = text.range(of: "👩‍👩‍👧")

            isShown = false
            settle()
            #expect(!label.isRealized)
            #expect(editor.selectedRange == text.range(of: "👩‍👩‍👧"))
            isShown = true
            settle()
            #expect(label.isRealized)
            #expect(editor.tkRun("dump", "-image", "-window", "1.0", "end").list.map { $0.suffix(4) }.count == 6)
            #expect(editor.tkRun("dump", "-image", "-window", "1.0", "end").list[2] == objects[2])
            #expect(editor.tkRun("dump", "-image", "-window", "1.0", "end").list[5] == objects[5])
            #expect(editor.selectedText == "👩‍👩‍👧")
            #expect(taggedText(editor) == ["end"])
            #expect(text == "🎉🎉 " + Self.emoji)

            // New text means a new start.
            isShown = false
            settle()
            text = "new"
            isShown = true
            settle()
            #expect(taggedText(editor) == [])
            #expect(editor.tkRun("dump", "-image", "-window", "1.0", "end").list.isEmpty)
            #expect(!label.isRealized)
        }
    }

    @Test func editorsInsideEditorsCanBeDeleted() {
        @State var outerText = "outer"
        @State var innerText = "inner"
        let outer = TextEditor($outerText)
        let inner = TextEditor($innerText, columns: 10, lines: 2)
        outer.embed(inner, at: outerText.endIndex)
        inner.embed(Button("x") {})
        withWindow({ outer }) { _ in
            _ = outer.tkRun("delete", "1.0", "end")
            settle()
            #expect(outerText == "")
            #expect(innerText == "inner")
            #expect(!inner.isRealized)
        }
    }

    @Test func editorsWithEverythingAreReleased() {
        weak var editor: TextEditor?
        do {
            @State var text = "some text"
            let strong = TextEditor($text)
            editor = strong
            strong.onSelectionChange { _ in }
            strong.addLink(text.startIndex..<text.endIndex) {}
            strong.embed(Button("x") {})
            withWindow({ strong }) { _ in }
        }
        #expect(editor == nil)
    }
}
