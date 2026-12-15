# Managing State

Keep your data in `@State`, and the interface updates when it changes.

## Use state

```swift
@State var items = ["Milk", "Bread"]

Label("\(items.count) items")
Button("Clear") { items = [] }
    .disabled(items.isEmpty)
```

Clicking Clear empties the list. The label then says "0 items", and the button turns itself off.

This works wherever the docs say "Updates when its state changes." For any other property, use ``Modifiable/set(_:to:)``:

```swift
Label("\(balance)")
    .set(\.textColor, to: balance < 0 ? .red : .text)
```

Updates happen once the current event is over, so changing several values in a row causes only one update.

## Add and remove widgets

Use `if`, `switch`, and `for` inside a container:

```swift
VStack {
    for item in items { Label(item) }
    if items.isEmpty { Label("No items", color: .secondaryText) }
}
```

When `items` changes, the stack throws out its old labels and makes new ones. Give the changing part its own stack, so that the rest of the window is left alone.

A text field that gets replaced loses its cursor. To keep a widget, create it outside the braces and store it in a constant.

If you only want to hide something, use ``Modifiable/visible(_:)``.

## Let controls change values

Controls that edit a value need a ``Binding``. Write `$` to get one, and use dots to reach inside:

```swift
struct Address { var street = "", city = "" }

struct Person {
    var name = ""
    var address = Address()
}

@State var person = Person()

TextField($person.name)
TextField($person.address.city)
```

You can also make a binding that converts its value. This one stores Celsius but edits Fahrenheit:

```swift
var fahrenheit: Binding<Double> {
    Binding(
        get: { celsius * 9 / 5 + 32 },
        set: { celsius = ($0 - 32) * 5 / 9 }
    )
}
```

## Make your own components

A ``Component`` is a piece of interface you can reuse. Use `@State` for data it owns, and `@Binding` for data it's given:

```swift
struct VolumeControl: Component {
    @Binding var volume: Double
    @State var isMuted = false

    var body: Widget {
        HStack {
            Checkbox("Mute", isOn: $isMuted)
            Slider($volume).disabled(isMuted)
        }
    }
}
```

Add it to a window with `VolumeControl(volume: $volume)`.

## Share data between windows

Put the data in a `@MainActor` class and give each window the same object:

```swift
@MainActor
final class Library {
    @State var books: [String] = []
    @State var selection: String?

    func add(_ title: String) { books.append(title) }
}
```

Read it with `library.books`, or bind to it with `library.$selection`.

## Keep a value until next time

Use ``AppStorage`` for settings:

```swift
@AppStorage("playsSounds") var playsSounds = true

Checkbox("Play sounds", isOn: $playsSounds)
```

## Run code when a value changes

```swift
TextEditor($text)
    .onChange(of: text) { newText in saveDraft(newText) }
```
