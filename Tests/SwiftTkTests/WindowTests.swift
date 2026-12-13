import Testing

@testable import SwiftTk

#if os(Linux)
private let isLinux = true
#else
private let isLinux = false
#endif

@MainActor
@Suite(.serialized)
struct WindowTests {
    @Test func windowsCanBeReopened() {
        @State var title = "First"
        var closes = 0
        let window = Window(title) { Label("x") }.onClose { closes += 1 }
        withWindow(window) { _ in
            #expect(window.tk.run("wm", "title", window.path!).string == "First")
            window.close()
            #expect(!window.isOpen)
            title = "Second"
            window.show()
            settle()
            #expect(window.tk.run("wm", "title", window.path!).string == "Second")
        }
        #expect(closes == 2)
    }

    @Test func windowsCanRefuseToClose() {
        var mayClose = false
        let window = Window("x") { Label("x") }.shouldClose { mayClose }
        withWindow(window) { _ in
            let command = window.tk.run("wm", "protocol", window.path!, "WM_DELETE_WINDOW").list
            window.tk.run(words: command)
            #expect(window.isOpen)
            mayClose = true
            window.tk.run(words: command)
            #expect(!window.isOpen)
        }
    }

    private func attribute(_ name: String, of window: Window) -> String {
        window.tk.run("wm", "attributes", window.path!, name).string
    }

    /// Settings apply when they're made before the window opens, and again
    /// when it reopens.
    @Test func settingsSurviveReopening() {
        startTk
        let window = Window("x", width: 200, height: 100) { Label("x") }
        window.position = CGPoint(x: 140, y: 130)
        window.isAlwaysOnTop = true
        window.hasUnsavedChanges = true
        window.documentURL = URL(fileURLWithPath: "/etc/hosts")
        window.icon = Image(width: 16, height: 16) { _, _ in .red }
        #expect(window.position == CGPoint(x: 140, y: 130))
        withWindow(window) { _ in
            for _ in 1...2 {
                #expect(window.position == CGPoint(x: 140, y: 130))
                #expect(attribute("-topmost", of: window) == "1")
                if !isLinux {
                    #expect(attribute("-modified", of: window) == "1")
                    #expect(attribute("-titlepath", of: window) == "/etc/hosts")
                }
                window.close()
                settle()
                window.show()
                settle()
            }
            window.position = CGPoint(x: 160, y: 150)
            settle()
            #expect(window.position == CGPoint(x: 160, y: 150))
            window.hasUnsavedChanges = false
            window.documentURL = nil
            if !isLinux {
                #expect(attribute("-modified", of: window) == "0")
                #expect(attribute("-titlepath", of: window) == "")
            }
        }
    }

    @Test(arguments: [(200, 100), (nil, nil)] as [(Int?, Int?)])
    func windowsCanBeCentered(width: Int?, height: Int?) {
        let window = Window("x", width: width, height: height) { Label("Some text in a window") }.center()
        withWindow(window) { _ in
            @MainActor func expectCentered() {
                let screen = window.tk.run("winfo", "screenwidth", window.path!).int
                let middle = window.position!.x + window.size.width / 2
                #expect(abs(middle - Double(screen) / 2) <= 1)
            }
            expectCentered()
            window.position = CGPoint(x: 10, y: 60)
            settle()
            window.center()
            settle()
            expectCentered()
        }
    }

    /// Minimizing needs a window manager, which the Linux tests don't have.
    @Test(.enabled(if: !isLinux)) func windowsCanBeMinimized() {
        let window = Window("x") { Label("x") }
        window.isMinimized = true
        withWindow(window) { _ in
            #expect(window.isMinimized)
            window.isMinimized = false
            settle()
            #expect(!window.isMinimized)
            window.isMinimized = true
            settle()
            #expect(window.isMinimized)
            window.show()
            settle()
            #expect(!window.isMinimized)
            window.isMinimized = true
            window.close()
            #expect(!window.isMinimized, "the next time, it opens as usual")
        }
    }

    @Test func menusFollowState() {
        startTk
        @State var canSave = false
        @State var wraps = true
        var saves = 0
        let window = Window("Menus") { Label("x") }.menuBar {
            Menu("File") {
                MenuItem("Save", shortcut: .primary("s"), isEnabled: canSave) { saves += 1 }
                MenuDivider()
                MenuToggle("Wrap", isOn: $wraps)
            }
        }
        withWindow(window) { _ in
            @MainActor func fileMenu() -> String {
                let bar = window.tkOption("-menu")
                return window.tk.run(bar, "entrycget", 0, "-menu").string
            }
            #expect(window.tk.run(fileMenu(), "entrycget", 0, "-state").string == "disabled")
            canSave = true
            settle()
            window.tk.run(fileMenu(), "invoke", 0)
            #expect(saves == 1)
            window.tk.run(fileMenu(), "invoke", 2)
            #expect(!wraps)
            settle()
            let shortcut = KeyShortcut.primary("s").sequence
            #expect(window.tk.run("bind", window.path!, shortcut).string != "")
            canSave = false
            settle()
            #expect(window.tk.run("bind", window.path!, shortcut).string == "")
        }
    }

    @Test func eventsAreDecoded() {
        startTk
        let canvas = Canvas(width: 100, height: 100)
        var clicks: [MouseEvent] = []
        var keys: [KeyEvent] = []
        canvas.on(.click) { clicks.append($0) }.on(.keyPress) { keys.append($0) }
        withWindow({ canvas }) { _ in
            canvas.sendEvent("<Button-1>", "-x", 12, "-y", 34, "-state", 1)
            #expect(clicks.map(\.location) == [CGPoint(x: 12, y: 34)])
            #expect(clicks.first?.modifiers == .shift)
            canvas.tk.run("focus", "-force", canvas.corePath!)
            settle()
            canvas.sendEvent("<KeyPress>", "-keysym", "Return")
            #expect(keys.map(\.key) == [.return])
        }
    }

    @Test func canvasItemsChange() {
        let canvas = Canvas()
        let box = canvas.add(Rectangle(CGRect(x: 0, y: 0, width: 10, height: 10), fill: .red))
        let text = canvas.add(CanvasText("hi", center: CGPoint(x: 50, y: 50)))
        withWindow({ canvas }) { _ in
            box.move(dx: 5, dy: 6)
            box.fill = nil
            #expect(canvas.tkRun("coords", 1).doubles == [5, 6, 15, 16])
            #expect(canvas.tkRun("itemcget", 1, "-fill").string == "")
            #expect(box.frame == CGRect(x: 5, y: 6, width: 10, height: 10))
            canvas.remove(text)
            #expect(canvas.tkRun("find", "all").list == ["1"])
        }
    }

    @Test func valuesAreConverted() throws {
        startTk
        #expect(Color(hex: 0x0A0B0C).tclValue.text == "#0a0b0c")
        #expect(Color(hue: 1 / 3, saturation: 1, brightness: 1) == Color(hex: 0x00FF00))
        #expect(Color(tkHex: "#ff0000") == Color(hex: 0xFF0000))
        #expect(KeyShortcut("a", [.shift, .control]).sequence == "<Control-Shift-Key-A>")
        #expect(throws: TkError.self) { try Image(data: Data([1, 2, 3])) }
        let image = Image(width: 3, height: 2) { x, _ in x == 0 ? .red : .blue }
        #expect(image.size == CGSize(width: 3, height: 2))
        withWindow({ Label(image: image); Button("x", image: image) {} }) { _ in }
        withWindow({ Label("x", font: .title.italic(), color: .secondaryText) }) { _ in }
    }

    /// This test doesn't run on macOS, because it replaces the contents of the clipboard.
    @Test(.enabled(if: isLinux)) func clipboardHoldsText() {
        startTk
        Clipboard.text = "copied 🎉"
        #expect(Clipboard.text == "copied 🎉")
    }

    /// Runs the event loop in the same way as an app.
    @Test func timersRunUntilTheWindowCloses() {
        startTk
        var ticks = 0
        let window = Window("Timer") { Label("x") }
        window.every(.milliseconds(10)) {
            ticks += 1
            if ticks == 3 { window.close() }
        }
        window.show()
        Runtime.shared.run()
        #expect(ticks == 3)
    }
}

extension TclValue {
    fileprivate var text: String? { if case .string(let text) = self { text } else { nil } }
}
