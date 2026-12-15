# SwiftTk

Write desktop apps for macOS and Linux in Swift. SwiftTk uses the Tk toolkit underneath, but you never write any Tcl.

```swift
import SwiftTk

@main
struct Counter: App {
    @State var count = 0

    var body: Window {
        Window("Counter") {
            Label("\(count)", font: .largeTitle)
            HStack {
                Button("−") { count -= 1 }
                Button("Reset") { count = 0 }
                    .disabled(count == 0)
                Button("+") { count += 1 }
            }
        }
    }
}
```

<img src="Sources/SwiftTk/SwiftTk.docc/Resources/counter@2x.png" width="186" alt="The counter app">
<img src="Sources/SwiftTk/SwiftTk.docc/Resources/gallery@2x.png" width="600" alt="The gallery app, showing many kinds of controls">

Whenever `count` changes, the number in the window changes too.

You get styled text editing, tables, menus, dialogs, and a canvas for drawing. Apps use native controls on macOS and Tk's own on Linux, and `async`/`await` works on both.

## Install

You need Swift 6.2 or later, and Tk 8.6 or 9 with its development files:

```sh
brew install tcl-tk pkgconf              # macOS 13 or later
sudo apt install tk-dev pkg-config       # Debian, Ubuntu
sudo dnf install tk-devel pkgconf        # Fedora
```

Add the package to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/cdcarter-max/swift-tk.git", from: "0.1.0")
]
```

Then add the library to your target:

```swift
dependencies: [.product(name: "SwiftTk", package: "swift-tk")]
```

[Getting Started](Sources/SwiftTk/SwiftTk.docc/Guides/GettingStarted.md) walks through a first app.

## Examples

Try one with `swift run Gallery`.

| Example | What it does |
| --- | --- |
| [`Counter`](Examples/Counter) | The app above |
| [`TemperatureConverter`](Examples/TemperatureConverter) | Converts Celsius and Fahrenheit as you type |
| [`TodoList`](Examples/TodoList) | Keeps a to-do list |
| [`Notepad`](Examples/Notepad) | Edits text files, with menus and shortcuts |
| [`Sketchpad`](Examples/Sketchpad) | Draws with the mouse |
| [`Clock`](Examples/Clock) | Shows an analog clock |
| [`Gallery`](Examples/Gallery) | Shows most of the widgets |

## Documentation

Read the [full documentation](https://cdcarter-max.github.io/swift-tk/documentation/swifttk/) online.

To build it yourself, run `Scripts/generate-docs.sh --open`, or choose Product > Build Documentation in Xcode.

You can also read the guides here:

- [Getting Started](Sources/SwiftTk/SwiftTk.docc/Guides/GettingStarted.md)
- [Managing State](Sources/SwiftTk/SwiftTk.docc/Guides/FollowingState.md)
- [Arranging Widgets](Sources/SwiftTk/SwiftTk.docc/Guides/ArrangingWidgets.md)
- [Drawing on a Canvas](Sources/SwiftTk/SwiftTk.docc/Guides/DrawingOnACanvas.md)
- [Events, Menus, and Dialogs](Sources/SwiftTk/SwiftTk.docc/Guides/EventsMenusAndDialogs.md)
- [Doing Slow Work](Sources/SwiftTk/SwiftTk.docc/Guides/DoingSlowWork.md)
- [Moving from SwiftUI](Sources/SwiftTk/SwiftTk.docc/Guides/ComingFromSwiftUI.md)
- [Moving from Tcl or Tkinter](Sources/SwiftTk/SwiftTk.docc/Guides/ComingFromTk.md)

## Contributing

Start with [How It Works](Sources/SwiftTk/SwiftTk.docc/Guides/HowItWorks.md). The tests open real windows, so on Linux they need `xvfb-run`:

```sh
swift test             # macOS
xvfb-run swift test    # Linux
```

## License

SwiftTk is available under the [BSD 3-Clause license](LICENSE).
