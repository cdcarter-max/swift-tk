internal import CTkBridge

/// Direct access to Tcl and Tk, for the things SwiftTk doesn't cover.
///
/// Each argument is one word of the command. Nothing needs quoting:
///
/// ```swift
/// try Tcl.call("wm", "iconname", window.tkPath ?? ".", "Notes")
/// let scale = try Tcl.call("tk", "scaling").double
/// ```
///
/// To change a widget, use ``Modifiable/withTk(_:)``.
///
/// - Important: SwiftTk doesn't notice changes you make here, and may undo
///   them. Don't destroy or move its widgets.
@MainActor
public enum Tcl {
    /// The version of Tcl, such as `9.0.1`.
    public static var version: String { Runtime.shared.interpreter.run("info", "patchlevel").string }

    /// Runs a command and returns its result.
    ///
    /// - Throws: ``TkError/commandFailed(_:)`` if Tcl reports an error.
    @discardableResult
    public static func call(_ words: any TclRepresentable...) throws(TkError) -> TclResult {
        try call(words: words)
    }

    /// Runs a command made of an array of words.
    ///
    /// - Throws: ``TkError/commandFailed(_:)`` if Tcl reports an error.
    @discardableResult
    public static func call(words: [any TclRepresentable]) throws(TkError) -> TclResult {
        try Runtime.shared.interpreter.attempt(words: words)
    }

    /// Runs a Tcl script.
    ///
    /// - Warning: Tcl runs everything in the script. Never put text from the
    ///   user in it. Use ``call(_:)`` instead.
    /// - Throws: ``TkError/commandFailed(_:)`` if Tcl reports an error.
    @discardableResult
    public static func evaluate(_ script: String) throws(TkError) -> TclResult {
        try Runtime.shared.interpreter.attempt("eval", script)
    }

    /// Makes a Tcl command that runs a Swift closure, to pass to ``call(_:)``.
    ///
    /// The closure receives any arguments Tcl adds. It's kept until the app
    /// quits. For a widget's own callbacks, use ``TkWidget/command(arguments:_:)``.
    public static func command(_ action: @escaping @MainActor ([String]) -> Void) -> TclValue {
        commandWord(Runtime.shared.callbacks.add { action($0); return false })
    }

    /// Makes a Tcl command that runs a Swift closure and returns its result to
    /// Tcl.
    public static func command(
        returning action: @escaping @MainActor ([String]) -> any TclRepresentable
    ) -> TclValue {
        commandWord(Runtime.shared.callbacks.add(returningHandler(action)))
    }
}

/// The Tk side of a widget. You get one from ``Modifiable/withTk(_:)``.
@MainActor
public struct TkWidget {
    /// The path name of the Tk widget.
    public let path: String
    /// The path name of the frame around the widget and its scroll bars. The
    /// same as ``path`` if there's no such frame.
    public let outerPath: String
    let callbacks: CallbackBag

    /// Runs one of the widget's own commands, such as `["state", "pressed"]`.
    ///
    /// - Throws: ``TkError/commandFailed(_:)`` if Tcl reports an error.
    @discardableResult
    public func call(_ words: any TclRepresentable...) throws(TkError) -> TclResult {
        try Tcl.call(words: [path] + words)
    }

    /// Sets a Tk option, such as `-takefocus`.
    ///
    /// - Throws: ``TkError/commandFailed(_:)`` if there's no such option or the
    ///   value isn't valid.
    public func configure(_ option: String, _ value: any TclRepresentable) throws(TkError) {
        try call("configure", option, value)
    }

    /// Makes a Tcl command that runs a Swift closure while the widget is on
    /// screen.
    ///
    /// The closure receives `arguments`, in which Tk may replace codes such as
    /// `%P`, and then any arguments Tcl adds.
    public func command(
        arguments: [String] = [], _ action: @escaping @MainActor ([String]) -> Void
    ) -> TclValue {
        commandWord(callbacks.add { action($0); return false }, arguments)
    }

    /// Makes a Tcl command that runs a Swift closure and returns its result to
    /// Tcl. See ``command(arguments:_:)``.
    public func command(
        arguments: [String] = [], returning action: @escaping @MainActor ([String]) -> any TclRepresentable
    ) -> TclValue {
        commandWord(callbacks.add(returningHandler(action)), arguments)
    }
}

extension Widget {
    /// The path name of the Tk widget, or `nil` while it isn't on screen.
    public var tkPath: String? { corePath }
}

extension Modifiable where Self: Widget {
    /// Changes the Tk widget directly, for options SwiftTk doesn't have.
    ///
    /// ```swift
    /// // Allows at most four characters.
    /// TextField($code).withTk { tk in
    ///     let isShort = tk.command(arguments: ["%P"], returning: { $0[0].count <= 4 })
    ///     try tk.configure("-validatecommand", isShort)
    ///     try tk.configure("-validate", "key")
    /// }
    /// ```
    ///
    /// The closure runs each time the widget appears on screen, because Tk
    /// creates it anew. Errors are printed.
    @discardableResult
    public func withTk(_ action: @escaping @MainActor (TkWidget) throws -> Void) -> Self {
        addTkAction(action)
        return self
    }
}

@MainActor
private func commandWord(_ id: Int, _ arguments: [String] = []) -> TclValue {
    .list([.string(callbackCommand), .int(id)] + arguments.map { .string($0) })
}

@MainActor
private func returningHandler(
    _ action: @escaping @MainActor ([String]) -> any TclRepresentable
) -> CallbackRegistry.Handler {
    { arguments in
        // Set this last: the action may run commands that call back too.
        let result = action(arguments).tclValue.makeObject()
        ctk_set_callback_result(result)
        return false
    }
}
