# How It Works

The design of SwiftTk, for contributors.

## The three targets

- `CTclTk` finds the installed Tcl/Tk through `pkg-config`.
- `CTkBridge` is a thin layer of C. It hides Tcl's macros and the differences between 8.6 and 9.
- `SwiftTk` is the library itself, all in Swift.

## Talking to Tk

`Interpreter` runs every Tk command. Each word of a command is a Swift value that becomes its own Tcl object. SwiftTk never builds a script out of text, so nothing needs quoting and Tcl can't run what a user types.

Tk calls back with the number of a Swift closure, which `CallbackRegistry` looks up. Each widget keeps its closures in a `CallbackBag` and removes them when it leaves the screen.

## Widgets

A ``Widget`` keeps its options and event handlers in Swift. When its window opens, SwiftTk creates the Tk widget and applies them. The code calls this *realizing* the widget. If you remove a widget, its Tk half is destroyed but the Swift half remains, so you can add it again.

For layout, a container works out a `GridPlan`, which says where each child goes and what expands. It then applies the plan with Tk's `grid` command.

## Updates

This is all in `Effect.swift`. An `Effect` is a closure that runs again when state it read changes. While it runs, any ``State`` it reads adds it to a list of observers. Labels, containers, menus, and drawings all use effects.

When a state changes, its observers go to the `Scheduler`, which runs them after the current event, oldest first. Containers are older than their children, so a container removes outdated children before they try to update.

## Styles

A ttk style belongs to one theme. `StyleRegistry` gives each ``WidgetStyle`` a name, and sets it up again in every theme the app uses.

## The event loop

`Runtime` handles Tk events one at a time until the last window closes. After each one, it runs any waiting effects.

`@MainActor` tasks need a turn too. On macOS they get one automatically, because Tk uses the system's run loop. On Linux, `CTkBridge` makes Tk's event loop watch the main dispatch queue.

## Tests

The tests open real windows, send them events, and check what Tk shows. Any Tk error fails the test.

```sh
swift test             # macOS
xvfb-run swift test    # Linux
```

On macOS, use Tk 9. With 8.6, the test run can stop early without reporting a failure, because that version interferes with the test runner's run loop. Apps aren't affected, and neither is Linux.
