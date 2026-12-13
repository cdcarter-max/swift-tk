import Testing

@testable import SwiftTk

@MainActor
@Suite(.serialized)
struct WidgetTests {
    @Test func labelsFollowState() {
        @State var count = 1
        let label = Label("Count: \(count)")
        withWindow({ label }) { _ in
            #expect(label.tkOption("-text") == "Count: 1")
            count = 2
            settle()
            #expect(label.tkOption("-text") == "Count: 2")
        }
    }

    /// Tcl must not evaluate text from the user or change any of its characters.
    @Test(arguments: [
        "[exit] $env(HOME) {", "a \"b\" \\n }", "line\nbreak", "naïve 日本語", "🎉👩‍👩‍👧", "nul\0byte", "", "-text",
    ])
    func textIsPassedLiterally(_ text: String) {
        @State var value = text
        let label = Label(text)
        let field = TextField($value)
        let editor = TextEditor($value)
        withWindow({ label; field; editor }) { _ in
            #expect(label.tkOption("-text") == text)
            #expect(editor.tkRun("get", "1.0", "end-1c").string == text)
            editor.insert("+" + text)
            settle()
            #expect(value == "+" + text + text)
            #expect(field.tkRun("get").string == value)
        }
    }

    @Test func buttonsPerformTheirAction() {
        var presses = 0
        @State var isAllowed = true
        let button = Button("Press") { presses += 1 }.enabled(isAllowed)
        withWindow({ button }) { _ in
            _ = button.tkRun("invoke")
            #expect(presses == 1)
            isAllowed = false
            settle()
            _ = button.tkRun("invoke")
            button.press()
            #expect(presses == 1)
        }
    }

    @Test func returnPressesTheDefaultButton() {
        var presses = 0
        @State var text = ""
        @State var isAllowed = false
        let button = Button("OK") { presses += 1 }.defaultAction().enabled(isAllowed)
        let field = TextField($text)
        let editor = TextEditor($text)
        withWindow({ button; field; editor }) { _ in
            @MainActor func pressReturn(in widget: Widget) {
                widget.tk.run("focus", "-force", widget.corePath!)
                settle()
                widget.sendEvent("<KeyPress>", "-keysym", "Return")
            }
            #expect(button.tkOption("-default") == "normal")
            pressReturn(in: field)
            #expect(presses == 0)

            isAllowed = true
            settle()
            #expect(button.tkOption("-default") == "active")
            pressReturn(in: field)
            #expect(presses == 1)
            pressReturn(in: editor)
            #expect(presses == 1, "Return starts a new line in an editor")
        }
    }

    @Test func textFieldsAreTwoWay() {
        @State var text = "one"
        let field = TextField($text)
        withWindow({ field }) { _ in
            #expect(field.tkRun("get").string == "one")
            _ = field.tkRun("insert", "end", "!")
            #expect(text == "one!")
            text = "two"
            settle()
            #expect(field.tkRun("get").string == "two")
        }
    }

    @Test func numberFieldsKeepTheLastValidValue() {
        @State var number = 5
        let field = TextField(value: $number)
        withWindow({ field }) { _ in
            _ = field.tkRun("insert", "end", "x")
            #expect(number == 5)
            #expect(!field.isValid)
            field.sendEvent("<FocusOut>")
            #expect(field.tkRun("get").string == "5")
            #expect(field.isValid)
            _ = field.tkRun("insert", "end", "7")
            #expect(number == 57)
        }
    }

    @Test func choicesAreTyped() {
        enum Size: CaseIterable { case small, medium, large }
        @State var size = Size.medium
        @State var isOn = false
        let group = RadioGroup(selection: $size, options: Size.allCases)
        let picker = Picker(selection: $size, options: Size.allCases)
        let checkbox = Checkbox("On", isOn: $isOn)
        withWindow({ group; picker; checkbox }) { _ in
            #expect(picker.tkRun("get").string == "medium")
            _ = (group.children[2] as! RadioButton).tkRun("invoke")
            #expect(size == .large)
            settle()
            #expect(picker.tkRun("get").string == "large")
            _ = picker.tkRun("current", 0)
            picker.sendEvent("<<ComboboxSelected>>")
            #expect(size == .small)
            _ = checkbox.tkRun("invoke")
            #expect(isOn)
            _ = checkbox.tkRun("invoke")
            #expect(!isOn)
        }
    }

    @Test func slidersRoundToSteps() {
        @State var value = 0.0
        let slider = Slider($value, in: 0...10, step: 2)
        withWindow({ slider }) { _ in
            _ = slider.tkRun("set", 4.9)
            #expect(value == 4)
            value = 8
            settle()
            #expect(slider.tkRun("get").double == 8)
        }
    }

    @Test func steppersEnforceTheirRange() {
        @State var value = 3
        let stepper = Stepper($value, in: 1...5)
        withWindow({ stepper }) { _ in
            _ = stepper.tkRun("set", 9)
            #expect(value == 3)
            _ = stepper.tkRun("set", 5)
            #expect(value == 5)
        }
    }

    @Test func containersFollowTheirStructure() {
        @State var names = ["a", "b"]
        let kept = Label("kept")
        let stack = VStack {
            for name in names { Label(name) }
            kept
        }
        withWindow({ stack }) { _ in
            let path = kept.path
            names = ["b", "c", "d"]
            settle()
            #expect(stack.children.map { ($0 as! Label).text } == ["b", "c", "d", "kept"])
            #expect(kept.path == path, "a widget that stays is not recreated")
            #expect(stack.tkRun("configure").string.isEmpty == false)
            #expect(kept.tk.run("grid", "slaves", stack.path!).list.count == 4)
        }
    }

    /// The label must not update after its container removes the item, because the index is invalid.
    @Test func removedChildrenNeverUpdate() {
        @State var items = ["a", "b", "c"]
        let stack = VStack {
            for index in items.indices { Label(items[index]) }
        }
        withWindow({ stack }) { _ in
            items = ["z"]
            settle()
            #expect(stack.children.count == 1)
        }
    }

    @Test func widgetsKeepTheirContentWhileOffScreen() {
        @State var isShown = true
        @State var text = "before"
        let editor = TextEditor($text)
        let canvas = Canvas()
        canvas.add(Oval(center: CGPoint(x: 5, y: 5), radius: 3, fill: .red))
        withWindow({ if isShown { editor; canvas } }) { _ in
            isShown = false
            settle()
            #expect(!editor.isRealized)
            text = "after"
            settle()
            isShown = true
            settle()
            #expect(editor.tkRun("get", "1.0", "end-1c").string == "after")
            #expect(canvas.tkRun("find", "all").list.count == 1)
        }
    }

    @Test func hiddenWidgetsTakeNoSpace() {
        @State var isShown = true
        let label = Label("x").visible(isShown)
        withWindow({ label; Label("y") }) { _ in
            #expect(label.tk.run("winfo", "ismapped", label.path!).bool)
            isShown = false
            settle()
            #expect(!label.tk.run("winfo", "ismapped", label.path!).bool)
        }
    }

    @Test func disablingAContainerDisablesItsContent() {
        let button = Button("x") {}
        let stack = VStack { button }
        withWindow({ stack }) { _ in
            stack.isEnabled = false
            #expect(button.tkRun("instate", "disabled").bool)
            button.isEnabled = false
            stack.isEnabled = true
            #expect(button.tkRun("instate", "disabled").bool)
            button.isEnabled = true
            #expect(!button.tkRun("instate", "disabled").bool)
        }
    }

    @Test func widgetsAreReleased() {
        @State var isShown = true
        weak var label: Label?
        withWindow({
            if isShown {
                let new = Label("x").on(.click) { _ in }
                let _ = label = new
                new
            }
        }) { _ in
            #expect(label != nil)
            isShown = false
            settle()
            #expect(label == nil)
        }
    }

    @Test func tabsFollowTheirSelection() {
        @State var index = 1
        let tabs = TabView(selection: $index) {
            Tab("One") { Label("1") }
            Tab("Two") { Label("2") }
        }
        withWindow({ tabs }) { _ in
            #expect(index == 1)
            #expect(tabs.tkRun("index", "current").int == 1)
            _ = tabs.tkRun("select", 0)
            settle()
            #expect(index == 0)
            #expect(tabs.tkRun("tab", 1, "-text").string == "Two")
        }
    }

    @Test func everyContainerAndValueControlCanBeShown() {
        withWindow({
            HStack { Label("a"); Spacer(); Divider(); Label("b") }
            GroupBox("Group") { ProgressBar(value: 0.5); ProgressBar() }
            SplitView { Label("left"); TextEditor(.init(get: { "" }, set: { _ in })) }
            ScrollView { for index in 0..<30 { Label("\(index)") } }
            MenuButton("Menu") { MenuItem("Item") {} }
            Grid { GridRow { Label("a").columnSpan(2) }; GridRow { Label("b"); Label("c") } }
        }) { _ in }
    }
}
