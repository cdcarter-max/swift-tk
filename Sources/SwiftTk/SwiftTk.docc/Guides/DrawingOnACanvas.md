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

See the `Sketchpad` and `Clock` examples for complete apps.
