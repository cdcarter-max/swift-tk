# Getting Started

Install Tk and write your first app.

## Install Tk

You need Swift 6.2 or later, and Tk 8.6 or 9 with its development files:

| System | Command |
| --- | --- |
| macOS 13 or later | `brew install tcl-tk pkgconf` |
| Debian, Ubuntu | `sudo apt install tk-dev pkg-config` |
| Fedora | `sudo dnf install tk-devel pkgconf` |

Anyone who runs your app needs Tk too. On Linux, the plain `tk` package is enough for them.

## Create a package

Run `swift package init --type executable` in a new folder called `Hello`, then change `Package.swift` to this:

```swift
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Hello",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/cdcarter-max/swift-tk.git", from: "0.1.0")
    ],
    targets: [
        .executableTarget(
            name: "Hello",
            dependencies: [.product(name: "SwiftTk", package: "swift-tk")]
        )
    ]
)
```

## Write the app

Put this in `Hello.swift`, replacing the generated source file. Don't call the file `main.swift`, because `@main` doesn't work there.

```swift
import SwiftTk

@main
struct Hello: App {
    @State var name = ""

    var body: Window {
        Window("Hello") {
            TextField($name)
            Label(name.isEmpty ? "What's your name?" : "Hello, \(name)!")
        }
    }
}
```

Start it with `swift run` and type your name. The label changes as you type.

`@State` tells SwiftTk to watch `name`. The text field gets `$name`, with a dollar sign, because it needs to change the value. The label only reads it, so it uses plain `name`.

## Add a button

Put a button below the label:

```swift
Button("Greet") { Dialog.alert("Hello, \(name)!") }
    .defaultAction()
    .disabled(name.isEmpty)
```

`defaultAction()` lets you press Return instead of clicking. `disabled` turns the button off until there's a name.

Next, read <doc:FollowingState> and <doc:ArrangingWidgets>. For complete apps, look in the `Examples` folder. `swift run Gallery` shows most of what's available.

## Fix common problems

**`tcl.h` not found:** Tk's development files or `pkg-config` are missing. `pkg-config --cflags tk` should print a path.

**"Tk could not start: no display name":** There's no screen, for example over SSH. On a server, start the app with `xvfb-run`.

**"prohibited flag(s): -DTCL_WITH_EXTERNAL_TOMMATH":** Ignore this warning. It comes from Homebrew's Tcl.
