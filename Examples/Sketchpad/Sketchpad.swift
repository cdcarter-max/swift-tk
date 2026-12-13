import SwiftTk

/// Draws lines on a canvas when the user drags.
@main
struct Sketchpad: App {
    @State var color = Color.blue
    @State var width = 4.0
    @State var strokes: [Line] = []

    let canvas = Canvas(width: 640, height: 420, background: .white)
    let palette: [Color] = [.black, .red, .orange, .green, .blue, .purple]

    var body: Window {
        Window("Sketchpad") {
            HStack {
                for swatch in palette { colorButton(swatch) }
                Button("More…") {
                    if let choice = Dialog.chooseColor(initial: color) { color = choice }
                }
                Spacer()
                Label("Width")
                Slider($width, in: 1...30, length: 120).fixedSize()
                Button("Undo") { canvas.remove(strokes.removeLast()) }
                    .disabled(strokes.isEmpty)
                Button("Clear") {
                    canvas.removeAll()
                    strokes = []
                }
                .disabled(strokes.isEmpty)
            }
            canvas
                .expand()
                .cursor(.crosshair)
                .on(.click) { mouse in
                    let start = mouse.location
                    strokes.append(canvas.add(Line([start, start], color: color, width: width, isSmooth: true)))
                }
                .on(.drag) { mouse in strokes.last?.path.append(mouse.location) }
        }
    }

    /// A small canvas that displays a color, with a ring around the selected color.
    func colorButton(_ swatch: Color) -> Widget {
        Canvas(width: 26, height: 26) {
            Oval(
                center: CGPoint(x: 13, y: 13), radius: 10, fill: swatch,
                stroke: swatch == color ? .text : nil, lineWidth: 3)
        }
        .cursor(.pointingHand)
        .on(.click) { _ in color = swatch }
    }
}
