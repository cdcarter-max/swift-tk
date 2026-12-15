# Working with the System

Open files, add settings, and use the menu bar or system tray.

## Show which file is open

```swift
Window(fileName) { TextEditor($text) }
    .set(\.documentURL, to: file)
    .set(\.hasUnsavedChanges, to: text != savedText)
```

On macOS, the file's icon appears in the title bar, and the close button shows a dot while there are changes.

## Open a web page or a file in another app

```swift
Desktop.open(URL(string: "https://swift.org")!)
```

## Open files from the Finder

```swift
func openFiles(_ files: [URL]) { open(files[0]) }
```

Add this to your ``App``. On macOS, the app needs a bundle that lists its file types. On Linux, you get the files named on the command line.

## Add a settings window

```swift
var settings: Window? {
    Window("Settings") { Checkbox("Play sounds", isOn: $playsSounds) }
}
```

Declare `playsSounds` with ``AppStorage`` to remember it.

This turns on the Settings item in the macOS app menu. On Linux, add a menu item that calls `showSettings()`.

## Place a window

```swift
Window("Timer") { Label(time) }
    .center()
    .set(\.isAlwaysOnTop, to: staysInFront)
```

``Window`` also has ``Window/position``, ``Window/isMinimized``, and ``Window/icon``.

## Use Tk 9 features

These need Tk 9, so check that they're available:

```swift
if TrayIcon.isAvailable {
    TrayIcon(icon) { MenuItem("Quit") { quit() } }.show()
}

SystemNotification.post("Download finished", message: file.name)

if Dialog.canPrint { try Dialog.print(canvas) }
```
