/// A short message in the corner of the screen.
///
/// ```swift
/// SystemNotification.post("Download finished", message: file.name)
/// ```
///
/// This needs Tk 9. See ``isAvailable``. The user can turn notifications off,
/// so don't rely on them for anything important. On macOS, they may appear
/// under the name Script Editor, because of how Tk sends them.
@MainActor
public enum SystemNotification {
    /// Whether the installed Tk can post notifications.
    public static var isAvailable: Bool { Runtime.shared.hasTkCommand("sysnotify") }

    /// Posts a notification.
    ///
    /// - Returns: `false` if it couldn't be posted. `true` doesn't mean the
    ///   user saw it.
    @discardableResult
    public static func post(_ title: String, message: String = "") -> Bool {
        guard isAvailable else { return false }
        let runtime = Runtime.shared
        let texts = runtime.windowingSystem == .aqua ? [title, message].map(withoutScriptSyntax) : [title, message]
        return (try? runtime.interpreter.attempt("tk", "sysnotify", texts[0], texts[1])) != nil
    }

    /// Replaces straight quotes and backslashes with characters that look
    /// alike.
    ///
    /// On macOS, Tk pastes the text between quotes in an AppleScript without
    /// escaping it. A quote in the text would end the string and let the rest
    /// run as a script.
    static func withoutScriptSyntax(_ text: String) -> String {
        var isOpen = false
        return String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            switch scalar {
            case "\"":
                isOpen.toggle()
                return isOpen ? "\u{201C}" : "\u{201D}"
            case "\\": return "\u{2216}"
            default: return scalar
            }
        }))
    }
}
