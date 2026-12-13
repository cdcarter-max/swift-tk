# Arranging Widgets

Lay out a window with stacks and grids.

## Stack widgets

``VStack`` goes from top to bottom, and ``HStack`` from left to right:

```swift
VStack(alignment: .leading, spacing: 12) {
    Label("Account", font: .title)
    HStack {
        Label("Signed in")
        Spacer()
        Button("Sign Out") { signOut() }
    }
    Divider()
}
```

Windows, group boxes, tabs, and scroll views already stack their content from top to bottom, so you don't need a `VStack` directly inside them.

## Line up columns

Use a ``Grid`` for forms:

```swift
Grid {
    GridRow { Label("Name"); TextField($name) }
    GridRow { Label("Email"); TextField($email) }
    GridRow { Checkbox("Subscribe to the newsletter", isOn: $subscribes).columnSpan(2) }
}
```

## Fill the window

When there's room to spare, some widgets grow to fill it:

| Widgets | Grow |
| --- | --- |
| ``TextEditor``, ``Table``, ``TabView``, ``SplitView``, ``ScrollView`` | In both directions |
| ``TextField``, ``ProgressBar`` | In width |
| ``Slider``, ``Spacer`` | In length |
| Everything else | Not at all |

Stacks and grids grow if something inside them does. To change how a widget behaves, use ``Modifiable/expand(_:)`` or ``Modifiable/fixedSize()``:

```swift
Button("Continue") { proceed() }.expand(.horizontal)
Slider($volume).fixedSize()
canvas.expand()
```

## Adjust a single widget

```swift
Label("Total").padding(.horizontal, 20)
Label("$12.50").align(.trailing)
Table(files) { Column("Name") { $0.name } }.minSize(width: 300, height: 200)
```

## Size the window

A window fits its content unless you give it a size. You can also set how small it may get:

```swift
Window("Editor", width: 800, height: 600) { TextEditor($text) }
    .set(\.minimumSize, to: CGSize(width: 400, height: 300))
```
