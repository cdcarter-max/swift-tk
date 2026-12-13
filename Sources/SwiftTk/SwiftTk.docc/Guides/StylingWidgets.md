# Styling Widgets

Change colors, borders, and spacing, or make your own theme.

## Style one widget

Describe the look with a ``WidgetStyle``, and apply it with ``Modifiable/style(_:)``:

```swift
extension WidgetStyle {
    static let danger = WidgetStyle()
        .foreground(.white)
        .background(.red)
        .background(.pink, when: .hover)
        .padding(horizontal: 14, vertical: 6)
}

Button("Delete") { delete() }.style(.danger)
```

Anything you leave out comes from the theme. See ``ControlState`` for what you can use with `when`.

On macOS, the standard ``Theme/aqua`` theme uses native controls, which ignore most colors. Switch to ``Theme/clam`` if you want your own colors there.

## Style every widget of a kind

```swift
init() {
    Theme.restyle(.table, with: WidgetStyle().rowHeight(28))
}
```

## Make a theme

Start from another theme and say what's different:

```swift
extension Theme {
    static let midnight = Theme.define("midnight", basedOn: .clam, styles: [
        (.all, WidgetStyle().background(Color(hex: 0x1E1E2E)).foreground(.white)),
        (.button, WidgetStyle().background(.indigo)),
    ])
}

init() {
    Theme.current = .midnight
}
```

You can change ``Theme/current`` while the app runs.

## Draw a control from images

A layout replaces the pieces a widget is made of. With images, you can draw a control however you like:

```swift
WidgetStyle().layout {
    StyleElement(image: normal, states: [(.pressed, pressed)], border: 8) {
        StyleElement("Button.label")
    }
}
```

The `border` is the part of the image that doesn't stretch. This works in every theme.

The Styles tab of the `Gallery` example shows all of this.
