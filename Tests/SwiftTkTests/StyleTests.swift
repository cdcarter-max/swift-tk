import Testing

@testable import SwiftTk

#if os(macOS)
private let isMac = true
#else
private let isMac = false
#endif

@MainActor
@Suite(.serialized)
struct StyleTests {
    private func look(_ widget: Widget, _ option: String, _ state: String...) -> String {
        widget.tk.run("ttk::style", "lookup", widget.tkOption("-style"), option, state).string
    }

    /// Runs `body` in a theme and then restores the old one.
    private func withTheme(_ theme: Theme, _ body: () -> Void) {
        startTk
        let old = Theme.current
        Theme.current = theme
        defer { Theme.current = old }
        body()
    }

    @Test func stylesApplyInTheirStates() {
        withTheme(.clam) {
            let style = WidgetStyle()
                .background(.red)
                .background(.blue, when: [.pressed, !.disabled])
                .padding(horizontal: 9, vertical: 4)
            let button = Button("x") {}.style(style)
            let plain = Button("y") {}
            withWindow({ button; plain }) { _ in
                let red = Color.red.tclValue.text
                #expect(look(button, "-background") == red)
                #expect(look(button, "-background", "active") == red, "the theme's hover color doesn't show")
                #expect(look(button, "-background", "pressed") == Color.blue.tclValue.text)
                #expect(look(button, "-background", "disabled") == "#dcdad5", "the theme's disabled color stays")
                #expect(look(button, "-padding") == "9 4")
                #expect(plain.tkOption("-style") == "")
                button.style = nil
                #expect(look(button, "-background") != red)
            }
        }
    }

    @Test(.enabled(if: isMac)) func nativeButtonsStayReadable() {
        withTheme(.aqua) {
            let button = Button("x") {}.style(WidgetStyle().background(.red).foreground(.white))
            withWindow({ button }) { _ in
                #expect(look(button, "-foreground") != Color.white.tclValue.text)
            }
        }
    }

    @Test func equalStylesShareOneName() {
        let first = Button("x") {}.style(WidgetStyle().foreground(.red))
        let second = Button("y") {}.style(WidgetStyle().foreground(.red))
        withWindow({ first; second }) { _ in
            #expect(first.tkOption("-style") == second.tkOption("-style"))
        }
    }

    @Test func stylesSurviveAThemeChange() {
        let label = Label("x").style(WidgetStyle().foreground(.purple))
        withWindow({ label }) { _ in
            for theme in [Theme.alt, .clam, .classic] {
                withTheme(theme) { #expect(look(label, "-foreground") == Color.purple.tclValue.text) }
            }
        }
    }

    @Test func everyWidgetAcceptsAStyle() {
        @State var text = ""
        @State var number = 1
        @State var amount = 0.5
        @State var isOn = true
        let style = WidgetStyle().background(.teal).font(.body.bold()).borderWidth(2)
        let table = Table([TableTests.Item(id: 1, name: "a")]) { Column("Name") { $0.name } }
            .style(style.rowHeight(40).part(.heading, WidgetStyle().foreground(.red)))
        let vertical = Slider($amount, axis: .vertical).style(style)
        withWindow({
            Button("a", style: .toolbar) {}.style(style)
            Checkbox("b", isOn: $isOn).style(style)
            RadioButton("c", value: 1, selection: $number).style(style)
            TextField($text).style(style)
            ComboBox($text, suggestions: ["x"]).style(style)
            Picker(selection: $number, options: [1, 2]).style(style)
            Stepper($number, in: 0...5).style(style)
            Slider($amount).style(style)
            vertical
            ProgressBar(value: amount).style(style)
            Divider().style(style)
            MenuButton("m") { MenuItem("x") {} }.style(style)
            GroupBox("g") { Label("x") }.style(style.part(.title, WidgetStyle().foreground(.red)))
            TabView { Tab("t") { Label("x") } }.style(style.part(.tab, WidgetStyle().padding(9)))
            SplitView { Label("x") }.style(style)
            HStack { Label("x") }.style(style)
            TextEditor($text).style(style)
            table
        }) { _ in
            #expect(vertical.tkOption("-style").hasSuffix(".Vertical.TScale"))
            #expect(look(table, "-rowheight") == "40")
            let heading = table.tkOption("-style") + ".Heading"
            #expect(table.tk.run("ttk::style", "lookup", heading, "-foreground").string == Color.red.tclValue.text)
        }
    }

    @Test func themesCanBeDefined() {
        startTk
        let night = Color(hex: 0x101020)
        let name = "night\(UInt32.random(in: 0...UInt32.max))"
        let theme = Theme.define(name, basedOn: .clam, styles: [
            (.all, WidgetStyle().background(night).foreground(.white)),
            (.button, WidgetStyle().padding(12)),
        ])
        let button = Button("x") {}
        let canvas = Canvas()
        @State var text = "x"
        let editor = TextEditor($text)
        let square = canvas.add(Rectangle(CGRect(x: 0, y: 0, width: 9, height: 9), fill: .windowBackground))
        withWindow({ button; canvas; editor }) { _ in
            let before = canvas.tkOption("-background")
            withTheme(theme) {
                #expect(Theme.current == theme)
                let lookup = { button.tk.run("ttk::style", "lookup", "TButton", $0).string }
                let disabled = button.tk.run("ttk::style", "lookup", "TButton", "-background", "disabled").string
                #expect(disabled == night.tclValue.text, "the parent's main colors are replaced everywhere")
                #expect(lookup("-padding") == "12 12")
                #expect(lookup("-relief") == "raised", "the rest comes from the parent")
                #expect(canvas.tkOption("-background") == night.tclValue.text)
                #expect(editor.tkOption("-foreground") == Color.white.tclValue.text)
                #expect(canvas.tkRun("itemcget", square.tkItem!, "-fill").string == night.tclValue.text)
            }
            #expect(canvas.tkOption("-background") == before)
        }
    }

    @Test func accentIsTheColorOfAFocusedSelection() {
        withTheme(.clam) { #expect(Color.accent.tclValue.text == "#4a6984") }
    }

    @Test func kindsCanBeRestyled() {
        startTk
        Theme.restyle(.named("Test.TButton"), with: WidgetStyle().foreground(.green))
        for theme in [Theme.clam, .alt] {
            withTheme(theme) {
                let color = Runtime.shared.interpreter.run("ttk::style", "lookup", "Test.TButton", "-foreground")
                #expect(color.string == Color.green.tclValue.text)
            }
        }
    }

    @Test func layoutsCanUseImages() {
        startTk
        let usual = Image(width: 12, height: 12) { _, _ in .orange }
        let pressed = Image(width: 12, height: 12) { _, _ in .brown }
        let style = WidgetStyle().layout {
            StyleElement(image: usual, states: [(.pressed, pressed)], border: 4) {
                StyleElement("Button.label")
            }
        }
        let button = Button("x") {}.style(style)
        withWindow({ button }) { _ in
            let layout = button.tk.run("ttk::style", "layout", button.tkOption("-style")).string
            #expect(layout.contains("SwiftTkImage"))
            #expect(layout.contains("Button.label"))
            withTheme(.clam) { settle() }
        }
    }

    @Test func tclCanBeCalled() throws {
        startTk
        #expect(Tcl.version.hasPrefix("\(tclMajorVersion)."))
        #expect(try Tcl.call("string", "length", "[exit] $x").int == 9)
        #expect(try Tcl.evaluate("expr {6 * 7}").int == 42)
        #expect(throws: TkError.self) { try Tcl.call("nonsense") }

        var received: [String] = []
        let store = Tcl.command { received = $0 }
        try Tcl.call("eval", TclValue.list([.string("eval"), store, .string("a b")]))
        #expect(received == ["a", "b"])

        // A callback inside another one keeps its own result.
        let inner = Tcl.command(returning: { _ in "inner" })
        let outer = Tcl.command(returning: { _ in
            ((try? Tcl.call("eval", inner).string) ?? "") + "+outer"
        })
        #expect(try Tcl.call("eval", outer).string == "inner+outer")
        #expect(try Tcl.call("eval", store).string == "")
    }

    @Test func widgetsCanBeReachedThroughTk() {
        @State var code = ""
        var runs = 0
        let field = TextField($code).withTk { tk in
            runs += 1
            let isShort = tk.command(arguments: ["%P"], returning: { $0[0].count <= 4 })
            try tk.configure("-validatecommand", isShort)
            try tk.configure("-validate", "key")
        }
        #expect(field.tkPath == nil)
        let window = Window("x") { field }
        withWindow(window) { _ in
            #expect(field.tkPath != nil)
            _ = field.tkRun("insert", 0, "ab c")
            #expect(code == "ab c")
            _ = field.tkRun("insert", "end", "d")
            #expect(code == "ab c")
            window.close()
            window.show()
            settle()
            #expect(runs == 2)
        }
    }
}

extension TclValue {
    fileprivate var text: String? { if case .string(let text) = self { text } else { nil } }
}
