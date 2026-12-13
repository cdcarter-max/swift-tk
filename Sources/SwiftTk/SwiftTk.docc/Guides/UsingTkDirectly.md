# Using Tk Directly

Reach the parts of Tk that SwiftTk doesn't cover.

## Change a widget

``Modifiable/withTk(_:)`` gives you the Tk side of a widget:

```swift
TextEditor($code).withTk { tk in
    try tk.configure("-insertwidth", 4)
    try tk.configure("-blockcursor", true)
}
```

The closure runs each time the widget appears on screen, because Tk creates it anew.

## Run a command

``Tcl/call(_:)`` runs any Tcl command. Pass each word separately:

```swift
let scale = try Tcl.call("tk", "scaling").double
```

You can pass strings, numbers, arrays, and SwiftTk values such as ``Color`` and ``Font``. Nothing needs quoting. Use ``Widget/tkPath`` to name a widget.

``Tcl/evaluate(_:)`` runs a whole script. Never put text from the user in one, because Tcl would run it.

## Get called back

``TkWidget/command(arguments:_:)`` turns a closure into a Tcl command. This field allows at most four characters:

```swift
TextField($code).withTk { tk in
    let isShort = tk.command(arguments: ["%P"], returning: { $0[0].count <= 4 })
    try tk.configure("-validatecommand", isShort)
    try tk.configure("-validate", "key")
}
```

## Load an extension

Extensions work if they're installed for the same version of Tcl:

```swift
try Tcl.call("package", "require", "tkdnd")
```

## What to watch out for

SwiftTk doesn't notice changes you make this way, and may undo them. Don't destroy its widgets, move them to other places, or set the variables they're linked to.
