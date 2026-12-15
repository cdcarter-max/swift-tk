# Moving from SwiftUI

What's different if you already know SwiftUI.

## The main difference

SwiftUI throws views away and makes new ones on every update. SwiftTk widgets are objects that stay around, and `body` runs only when they're created.

**Don't compute text ahead of time.** A constant never changes, so a label that uses one never updates:

```swift
let title = "\(count) items"
Label(title)             // never changes

Label("\(count) items")  // updates with count
```

A computed property or a function is fine.

**You can keep widgets and call methods on them:**

```swift
let editor = TextEditor($text)

Window("Notes") {
    editor
    Button("Insert Date") { editor.insert(Date().formatted()) }
}
```

**The order of modifiers rarely matters.** They change the widget instead of wrapping it in a new one.

## What things are called

| SwiftUI | SwiftTk |
| --- | --- |
| `View` | ``Widget``, or ``Component`` for your own |
| `Toggle` | ``Checkbox`` |
| `TextField("", text: $name)` | ``TextField``, as `TextField($name)` |
| `SecureField` | `TextField($password, isSecure: true)` |
| `ProgressView` | ``ProgressBar`` |
| `Text` | ``Label`` |
| `Link` | A ``Label`` with a link. See <doc:StyledText> |
| `TextField("", value: $price, format: …)` | `TextField(value: $price, format: …)` |
| `openURL` | ``Desktop/open(_:)`` |
| `List`, `OutlineGroup` | ``Table`` |
| `ForEach` | A `for` loop |
| `HSplitView` | ``SplitView`` |
| `.frame(maxWidth: .infinity)` | `.expand(.horizontal)` |
| `.onTapGesture` | `.on(.click)` |
| `.foregroundStyle` | The ``Label/textColor`` property |
| `ButtonStyle` and other styles | ``WidgetStyle`` |
| `Settings` | The ``App/settings`` property |
| `MenuBarExtra` | ``TrayIcon`` |
| `.alert`, `.fileImporter` | ``Dialog`` |
| `ObservableObject`, `@Observable` | A `@MainActor` class with `@State` properties |
