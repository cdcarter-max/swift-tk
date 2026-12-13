import SwiftTk

/// Displays shapes that the user can drag, and a chart that depends on a state.
struct CanvasDemo: Component {
    @State var values = [40.0, 75, 55, 90, 30]

    var body: Widget {
        HStack(spacing: 16) {
            GroupBox("Drag the shapes") { draggableShapes() }
            GroupBox("A live chart") {
                Canvas(width: 260, height: 260, background: .textBackground) {
                    for (index, value) in values.enumerated() {
                        let x = 20 + Double(index) * 45
                        Rectangle(CGRect(x: x, y: 240 - value * 2, width: 35, height: value * 2), fill: .accent)
                        CanvasText(
                            "\(Int(value))", at: CGPoint(x: x + 17, y: 237 - value * 2), anchor: .bottom, font: .caption)
                    }
                    Line(from: CGPoint(x: 10, y: 240), to: CGPoint(x: 250, y: 240))
                }
                Button("Shuffle") { values = values.map { _ in .random(in: 10...100) } }
            }
        }
    }

    func draggableShapes() -> Widget {
        let canvas = Canvas(width: 260, height: 290, background: .textBackground)
        let shapes: [CanvasItem] = [
            Oval(center: CGPoint(x: 70, y: 70), radius: 35, fill: .red),
            Rectangle(CGRect(x: 140, y: 50, width: 70, height: 70), fill: .green),
            Polygon([CGPoint(x: 130, y: 160), CGPoint(x: 180, y: 240), CGPoint(x: 80, y: 240)], fill: .blue),
        ]
        for shape in shapes {
            var last = CGPoint.zero
            canvas.add(shape)
                .on(.click) { mouse in
                    last = mouse.location
                    canvas.bringToFront(shape)
                }
                .on(.drag) { mouse in
                    shape.move(dx: mouse.location.x - last.x, dy: mouse.location.y - last.y)
                    last = mouse.location
                }
        }
        return canvas
    }
}
