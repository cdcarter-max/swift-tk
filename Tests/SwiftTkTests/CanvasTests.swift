import Testing

@testable import SwiftTk

@MainActor
@Suite(.serialized)
struct CanvasTests {
    @Test(arguments: Anchor.allCases)
    func itemsAreAnchored(_ anchor: Anchor) throws {
        startTk
        let canvas = Canvas(width: 200, height: 200)
        let image = Image(width: 20, height: 10) { _, _ in .red }
        let picture = canvas.add(CanvasImage(image, at: CGPoint(x: 100, y: 100), anchor: anchor))
        let text = canvas.add(CanvasText("hello", at: CGPoint(x: 100, y: 100), anchor: anchor))
        try withWindow({ canvas }) { _ in
            let bounds = try #require(picture.bounds)
            #expect(bounds.size == CGSize(width: 20, height: 10))
            let x: Double = ["nw": 100, "w": 100, "sw": 100, "ne": 80, "e": 80, "se": 80][anchor.rawValue] ?? 90
            let y: Double = ["nw": 100, "n": 100, "ne": 100, "sw": 90, "s": 90, "se": 90][anchor.rawValue] ?? 95
            #expect(bounds.origin == CGPoint(x: x, y: y))
            #expect(picture.center == CGPoint(x: x + 10, y: y + 5))

            picture.center = CGPoint(x: 50, y: 60)
            #expect(picture.bounds == CGRect(x: 40, y: 55, width: 20, height: 10))
            #expect(picture.center == CGPoint(x: 50, y: 60))

            #expect(canvas.tkRun("itemcget", text.number!, "-anchor").string == anchor.rawValue)
            #expect(text.position == CGPoint(x: 100, y: 100))
        }
    }

    @Test func textWrapsAndTurns() throws {
        startTk
        let canvas = Canvas(width: 300, height: 300)
        let text = canvas.add(
            CanvasText("several words in a row", at: CGPoint(x: 10, y: 150), anchor: .topLeading))
        try withWindow({ canvas }) { _ in
            let line = try #require(text.bounds)
            #expect(abs(line.width - Font.body.width(of: text.text)) <= 4)
            text.wrapWidth = 60
            text.lineAlignment = .center
            let wrapped = try #require(text.bounds)
            #expect(wrapped.width <= 64)
            #expect(wrapped.height >= line.height * 2)
            #expect(text.wrapWidth == 60)
            text.wrapWidth = nil
            text.angle = 90
            let turned = try #require(text.bounds)
            #expect(turned.height > turned.width)
            text.isVisible = false
            #expect(text.bounds == nil)
        }
        #expect(text.bounds == nil)
    }

    @Test func fontsMeasureText() {
        startTk
        let font = Font.system(size: 14)
        #expect(font.width(of: "") == 0)
        #expect(font.width(of: "ab") > font.width(of: "a"))
        #expect(font.width(of: "-displayof") > font.width(of: "-d"))
        #expect(font.width(of: "-d") > 0)
        #expect(font.width(of: "a\nlonger line") == font.width(of: "longer line"))
        #expect(font.size(28).width(of: "wide") > font.width(of: "wide"))
        #expect(font.ascent > font.descent)
        #expect(font.lineHeight >= font.ascent)
    }

    @Test func itemsCanBeFound() {
        let canvas = Canvas(width: 200, height: 200)
        func square(_ x: Double, _ size: Double) -> Rectangle {
            canvas.add(Rectangle(CGRect(x: x, y: 0, width: size, height: size), fill: .red))
        }
        let back = square(0, 100)
        let front = square(20, 20)
        let hidden = square(0, 100)
        hidden.isVisible = false
        let far = square(150, 20)
        #expect(canvas.items(at: .zero).isEmpty)
        #expect(canvas.closestItem(to: .zero) == nil)

        func same(_ found: [CanvasItem], _ expected: [CanvasItem]) -> Bool {
            found.map(ObjectIdentifier.init) == expected.map(ObjectIdentifier.init)
        }
        withWindow({ canvas }) { _ in
            let point = CGPoint(x: 30, y: 10)
            #expect(same(canvas.items(at: point), [front, back]))
            canvas.bringToFront(back)
            #expect(same(canvas.items(at: point), [back, front]))
            #expect(canvas.items(at: CGPoint(x: 140, y: 10)).isEmpty)
            #expect(same(canvas.items(at: CGPoint(x: 140, y: 10), tolerance: 12), [far]))
            #expect(same(canvas.items(in: CGRect(x: 10, y: -5, width: 50, height: 50)), [back, front]))
            #expect(
                same(canvas.items(in: CGRect(x: 10, y: -5, width: 50, height: 50), fullyInside: true), [front]))
            #expect(canvas.closestItem(to: CGPoint(x: 190, y: 50)) === far)
            canvas.removeAll()
            #expect(canvas.closestItem(to: point) == nil)
        }
    }

    @Test func widgetsCanBeOnACanvas() {
        @State var isAllowed = true
        var presses = 0
        let canvas = Canvas(width: 200, height: 200).enabled(isAllowed)
        let button = Button("Press") { presses += 1 }
        let item = canvas.add(CanvasWidget(button, at: CGPoint(x: 10, y: 20), anchor: .topLeading))
        let window = Window("x") { canvas }
        withWindow(window) { _ in
            let left = button.tk.run("winfo", "rootx", button.path!).int
            #expect(left - button.tk.run("winfo", "rootx", canvas.path!).int == 10)
            #expect(button.window === window)
            button.sendEvent("<<Invoke>>")
            #expect(presses == 1)

            isAllowed = false
            settle()
            #expect(button.tkRun("instate", "disabled").bool)
            isAllowed = true

            item.width = 150
            button.expand(.horizontal)
            settle()
            #expect(button.size.width == 150)

            item.isVisible = false
            settle()
            #expect(!button.tk.run("winfo", "ismapped", button.parent!.path!).bool)
            item.isVisible = true

            window.close()
            #expect(!button.isRealized)
            window.show()
            settle()
            #expect(button.tk.run("winfo", "ismapped", button.path!).bool)

            canvas.remove(item)
            #expect(!button.isRealized)
            #expect(canvas.tkRun("find", "all").list.isEmpty)
            #expect(canvas.tk.run("winfo", "children", canvas.corePath!).list.isEmpty)
            canvas.add(item)
            #expect(button.isRealized)
        }
    }

    @Test func redrawingKeepsWidgetsThatStay() {
        @State var text = "a"
        @State var showsField = true
        let field = TextField($text)
        weak var lastLabel: Label?
        let canvas = Canvas(width: 200, height: 200) {
            Rectangle(CGRect(x: 0, y: 0, width: text.count * 10, height: 10), fill: .red)
            if showsField { CanvasWidget(field, at: CGPoint(x: 100, y: 50)) }
            let label = Label(text)
            let _ = lastLabel = label
            CanvasWidget(label, at: CGPoint(x: 100, y: 100))
        }
        withWindow({ canvas }) { _ in
            field.tk.run("focus", "-force", field.corePath!)
            settle()
            weak let oldLabel = lastLabel
            let path = field.path
            for _ in 0..<5 {
                _ = field.tkRun("insert", "end", "b")
                settle()
            }
            #expect(text == "abbbbb")
            #expect(field.path == path)
            #expect(field.tk.run("focus").string == field.corePath)
            #expect(field.tk.run("winfo", "ismapped", field.path!).bool)
            #expect(oldLabel == nil)
            #expect(canvas.tk.run("winfo", "children", canvas.corePath!).list.count == 2)
            #expect(canvas.tkRun("find", "all").list.count == 3)

            showsField = false
            settle()
            #expect(!field.isRealized)
            #expect(canvas.tk.run("winfo", "children", canvas.corePath!).list.count == 1)
            showsField = true
            settle()
            #expect(field.tkRun("get").string == "abbbbb")
        }
    }

    @Test func widgetsMoveBetweenPlaces() {
        let label = Label("x")
        let first = Canvas(), second = Canvas()
        let stack = HStack { label }
        withWindow({ stack; first; second }) { _ in
            first.add(CanvasWidget(label, at: .zero))
            #expect(stack.children.isEmpty)
            let item = first.add(CanvasWidget(label, at: CGPoint(x: 5, y: 5)))
            #expect(first.items.count == 1 && first.items[0] === item)
            second.add(CanvasWidget(label, at: .zero))
            #expect(first.items.isEmpty)
            #expect(label.corePath!.hasPrefix(second.corePath!))
            #expect(first.tk.run("winfo", "children", first.corePath!).list.isEmpty)
        }
    }

    @Test func canvasesWithWidgetsAreReleased() {
        weak var canvas: Canvas?
        weak var label: Label?
        do {
            let newCanvas = Canvas()
            let newLabel = Label("x")
            newCanvas.add(CanvasWidget(newLabel, at: .zero))
            withWindow({ newCanvas }) { _ in }
            canvas = newCanvas
            label = newLabel
        }
        #expect(canvas == nil)
        #expect(label == nil)
    }

    @Test func drawingsAreExported() throws {
        let canvas = Canvas(width: 120, height: 80) {
            Rectangle(CGRect(x: 10, y: 10, width: 50, height: 50), fill: .accent)
            CanvasText("Exported", center: CGPoint(x: 60, y: 40))
            CanvasWidget(Button("Press") {}, at: CGPoint(x: 60, y: 60))
        }
        #expect(throws: TkError.self) { try canvas.postScript() }
        try withWindow({ canvas }) { _ in
            let whole = try canvas.postScript()
            #expect(whole.hasPrefix("%!PS-Adobe"))
            #expect(whole.contains("Exported"))
            let part = try canvas.postScript(of: CGRect(x: 0, y: 0, width: 20, height: 20))
            #expect(part != whole)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).ps")
            defer { try? FileManager.default.removeItem(at: url) }
            try canvas.writePostScript(to: url)
            #expect(try String(contentsOf: url, encoding: .utf8).hasPrefix("%!PS-Adobe"))
        }
    }
}
