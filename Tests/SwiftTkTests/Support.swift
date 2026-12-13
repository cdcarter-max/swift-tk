import Testing

@testable import SwiftTk

#if canImport(AppKit)
import AppKit

/// Tk creates its menus when AppKit reports that the app has launched. That never
/// happens here, because tests run inside a task rather than from `main()`.
@MainActor
let startTk: Void = {
    try! Runtime.start()
    let notification = Notification(name: NSApplication.didFinishLaunchingNotification)
    NSApplication.shared.delegate?.applicationDidFinishLaunching?(notification)
}()
#else
@MainActor private var tkThread: pthread_t?

/// On Linux the test runner may move the main actor between threads, but Tk
/// belongs to the thread that started it. Uses a new Tk after such a move.
@MainActor
var startTk: Void {
    if tkThread != pthread_self() {
        Runtime.abandon()
        tkThread = pthread_self()
    }
    _ = Runtime.shared
}
#endif

/// Shows widgets in a real window, runs `body`, and fails if Tk reported a problem.
@MainActor
func withWindow(
    @ListBuilder<Widget> _ content: @escaping @MainActor () -> [Widget],
    _ body: (Window) throws -> Void
) rethrows {
    let window = Window("Test", content: content)
    try withWindow(window, body)
}

@MainActor
func withWindow(_ window: Window, _ body: (Window) throws -> Void) rethrows {
    startTk
    var problems: [String] = []
    let previous = Diagnostics.handler
    Diagnostics.handler = { problems.append($0) }
    defer { Diagnostics.handler = previous }

    window.show()
    settle()
    defer {
        window.close()
        settle()
        #expect(problems == [])
    }
    try body(window)
}

@MainActor
func settle() { Runtime.shared.settle() }

extension Widget {
    /// Asks Tk for the value of an option, to check what is really on screen.
    func tkOption(_ name: String) -> String { tk.run(corePath!, "cget", name).string }

    func tkRun(_ words: any TclRepresentable...) -> TclResult { tk.run(words: [corePath!] + words) }

    func sendEvent(_ event: String, _ options: any TclRepresentable...) {
        tk.run(words: ["event", "generate", corePath!, event] + options)
        settle()
    }
}
