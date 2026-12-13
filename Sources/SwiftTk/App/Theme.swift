/// The look of buttons, fields, and other controls.
///
/// Apps use ``aqua`` on macOS and ``clam`` on Linux. To change the theme, set
/// ``current`` before the first window opens:
///
/// ```swift
/// init() {
///     Theme.current = .alt
/// }
/// ```
@MainActor
public struct Theme: Hashable {
    /// Tk's name for the theme.
    public let name: String

    /// Native macOS controls. Only available on macOS.
    public static let aqua = Theme(name: "aqua")
    /// Flat, lightly shaded controls.
    public static let clam = Theme(name: "clam")
    /// Simple beveled controls.
    public static let alt = Theme(name: "alt")
    /// Controls in the style of Motif.
    public static let classic = Theme(name: "classic")

    /// The themes available on this system.
    public static var available: [Theme] {
        Runtime.shared.interpreter.run("ttk::style", "theme", "names").list.sorted().map(Theme.init)
    }

    /// The theme in use. Setting an unavailable theme does nothing.
    public static var current: Theme {
        get { Theme(name: Runtime.shared.interpreter.run("ttk::style", "theme", "use").string) }
        set {
            guard available.contains(newValue) else { return }
            Runtime.shared.interpreter.run("ttk::style", "theme", "use", newValue.name)
        }
    }
}
