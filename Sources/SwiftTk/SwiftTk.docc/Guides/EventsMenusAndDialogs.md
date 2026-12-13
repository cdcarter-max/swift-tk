# Events, Menus, and Dialogs

Handle clicks and keys, add menus, ask questions, and open more windows.

## Handle events

Buttons and other controls have their own actions. For everything else, use ``Modifiable/on(_:preventDefault:perform:)``:

```swift
canvas.on(.move) { mouse in position = mouse.location }
canvas.on(.resize) { size in canvasSize = size }
field.on(.key(.escape)) { _ in name = "" }
field.on(.key("k", .control)) { _ in search() }
```

The widget still responds in its usual way. Pass `preventDefault: true` to stop that.

See ``EventKind`` for all the events.

## Add a menu bar

```swift
Window("Notes") { TextEditor($text) }
    .menuBar {
        Menu("File") {
            MenuItem("Save", shortcut: .primary("s"), isEnabled: hasChanges) { save() }
            MenuDivider()
            MenuItem("Close", shortcut: .primary("w")) { close() }
        }
        EditCommand.menu()
        Menu("View") {
            MenuToggle("Wrap Lines", isOn: $wrapsLines)
            MenuPicker(selection: $fontSize, options: [11, 13, 16])
        }
    }
```

`.primary` means Command on macOS and Control on Linux. `EditCommand.menu()` gives you a ready-made Edit menu. Menus update when their state changes, so Save is available only while there are changes.

Menus can also open from a button, with ``MenuButton``, or from a right-click, with ``Modifiable/contextMenu(content:)``.

## Ask the user

Each ``Dialog`` method waits for an answer and returns it:

```swift
guard Dialog.confirm("Delete this note?") else { return }

if let url = Dialog.openFile(types: [.text, .any]) {
    text = try String(contentsOf: url, encoding: .utf8)
}
```

## Open more windows

```swift
let preferences = Window("Preferences") {
    Checkbox("Play sounds", isOn: $playsSounds)
}

Button("Preferences…") { preferences.show() }
```

You can show the same window again after it's closed. Use ``Window/show(over:)`` if the user has to finish with the new window first, and ``Window/shouldClose(_:)`` to ask about unsaved changes.

The app quits when the last window closes.
