extension Dialog {
    /// Whether the installed Tk can print. This needs Tk 9.
    ///
    /// ```swift
    /// MenuItem("Print…", shortcut: .primary("p"), isEnabled: Dialog.canPrint) {
    ///     try? Dialog.print(editor)
    /// }
    /// ```
    public static var canPrint: Bool { Runtime.shared.hasTkCommand("print") }

    /// Opens a dialog for printing a drawing.
    ///
    /// The canvas must be on screen. On macOS, a copy of the drawing stays in
    /// `/tmp`.
    ///
    /// - Throws: ``TkError/commandFailed(_:)`` if the dialog can't open, for
    ///   example because there's no printer.
    public static func print(_ canvas: Canvas) throws(TkError) { try print(contentsOf: canvas) }

    /// Opens a dialog for printing the text of an editor, without its fonts,
    /// colors, or other styles.
    ///
    /// The editor must be on screen. On macOS, a copy of the text stays in
    /// `/tmp`.
    ///
    /// - Throws: ``TkError/commandFailed(_:)`` if the dialog can't open, for
    ///   example because there's no printer.
    public static func print(_ editor: TextEditor) throws(TkError) { try print(contentsOf: editor) }

    private static func print(contentsOf widget: Widget) throws(TkError) {
        guard canPrint else { throw .commandFailed("printing needs Tk 9") }
        guard let path = widget.corePath else { throw .commandFailed("only a widget on screen can be printed") }
        try Runtime.shared.interpreter.attempt("tk", "print", path)
    }
}
