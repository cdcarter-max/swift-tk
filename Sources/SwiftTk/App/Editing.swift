/// The system clipboard.
@MainActor
public enum Clipboard {
    /// The text on the clipboard, or `nil` if there isn't any. Set it to copy
    /// text.
    public static var text: String? {
        get { try? Runtime.shared.interpreter.attempt("clipboard", "get", "-type", "UTF8_STRING").string }
        set {
            Runtime.shared.interpreter.run("clipboard", "clear")
            if let newValue {
                Runtime.shared.interpreter.run("clipboard", "append", "-type", "UTF8_STRING", "--", newValue)
            }
        }
    }
}

/// Undo, copy, paste, and the other standard editing commands.
///
/// Commands act on the focused text control. Use ``menu()`` to add them all
/// to a menu bar.
@MainActor
public enum EditCommand: String, CaseIterable, Sendable {
    /// Undoes the last change.
    case undo = "Undo"
    /// Redoes the last undone change.
    case redo = "Redo"
    /// Cuts the selected text.
    case cut = "Cut"
    /// Copies the selected text.
    case copy = "Copy"
    /// Pastes from the clipboard.
    case paste = "Paste"
    /// Selects everything.
    case selectAll = "SelectAll"

    /// Sends the command to the focused widget.
    public func perform() {
        let interpreter = Runtime.shared.interpreter
        let focus = interpreter.run("focus").string
        if !focus.isEmpty { interpreter.run("event", "generate", focus, "<<\(rawValue)>>") }
    }

    /// Creates an Edit menu with all the commands and their usual shortcuts.
    public static func menu() -> Menu {
        Menu("Edit") {
            MenuItem("Undo", shortcut: .primary("z")) { undo.perform() }
            MenuItem("Redo", shortcut: .primaryShift("z")) { redo.perform() }
            MenuDivider()
            MenuItem("Cut", shortcut: .primary("x")) { cut.perform() }
            MenuItem("Copy", shortcut: .primary("c")) { copy.perform() }
            MenuItem("Paste", shortcut: .primary("v")) { paste.perform() }
            MenuDivider()
            MenuItem("Select All", shortcut: .primary("a")) { selectAll.perform() }
        }
    }
}
