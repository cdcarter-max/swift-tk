# Drawing on a Canvas

Draw charts, animations, and anything the user can drag around.

## Draw your data

List the shapes in braces, from back to front. The canvas redraws itself when its state changes, which suits charts and gauges:

```swift
@State var level = 0.7

Canvas(width: 200, height: 24) {
    Rectangle(CGRect(x: 0, y: 0, width: 200, height: 24), fill: .textBackground)
    Rectangle(CGRect(x: 0, y: 0, width: 200 * level, height: 24), fill: .accent)
}
```

Positions start at the top left corner.

## Label your drawing

An ``Anchor`` says which part of the text goes at the point. This label ends at the left edge of a chart:

```swift
CanvasText("100%", at: CGPoint(x: 40, y: 20), anchor: .trailing)
```

``Font/width(of:)`` tells you how much space text needs.

## Move things around

For animations and games, add shapes yourself and keep them in constants. This is faster, because only the shapes you change are updated:

```swift
let canvas = Canvas(width: 400, height: 300, background: .white)
let ball = canvas.add(Oval(center: CGPoint(x: 50, y: 50), radius: 20, fill: .red))

canvas.every(.milliseconds(16)) { ball.move(dx: 1, dy: 0.5) }
```

## Respond to the mouse

Shapes can be clicked:

```swift
ball.on(.click) { _ in ball.fill = .blue }
```

So can the canvas. This lets the user draw by dragging:

```swift
var stroke: Line?

canvas
    .cursor(.crosshair)
    .on(.click) { mouse in
        stroke = canvas.add(Line([mouse.location, mouse.location], color: .blue, width: 3))
    }
    .on(.drag) { mouse in stroke?.path.append(mouse.location) }
```

To find out what's under the pointer, use ``Canvas/items(at:tolerance:)`` or ``Canvas/closestItem(to:)``:

```swift
canvas.on(.click) { mouse in selected = canvas.items(at: mouse.location).first }
```

## Add widgets

A ``CanvasWidget`` puts a button or any other widget in the drawing. Widgets are always in front of shapes:

```swift
canvas.add(CanvasWidget(Button("Reset") { reset() }, at: CGPoint(x: 10, y: 10), anchor: .topLeading))
```

## Export

``Canvas/writePostScript(of:to:)`` saves the drawing as a PostScript file, which other tools can turn into a PDF.

See the `Sketchpad` and `Clock` examples for complete apps.
