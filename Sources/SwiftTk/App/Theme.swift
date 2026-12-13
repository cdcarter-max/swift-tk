/// The look of buttons, fields, and other controls.
///
/// Apps use ``aqua`` on macOS and ``clam`` on Linux. Set ``current`` to change
/// the theme at any time:
///
/// ```swift
/// init() {
///     Theme.current = .alt
/// }
/// ```
///
/// Make your own with ``define(_:basedOn:styles:)``.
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
            Runtime.shared.styles.themeDidChange()
        }
    }

    /// Makes a new theme from another one and some styles.
    ///
    /// ```swift
    /// extension Theme {
    ///     static let midnight = Theme.define("midnight", basedOn: .clam, styles: [
    ///         (.all, WidgetStyle().background(Color(hex: 0x1E1E2E)).foreground(.white)),
    ///         (.button, WidgetStyle().background(.indigo).padding(8)),
    ///     ])
    /// }
    ///
    /// Theme.current = .midnight
    /// ```
    ///
    /// Use fixed colors in the styles, not ones that come from the theme.
    ///
    /// - Precondition: No theme has this name yet.
    public static func define(
        _ name: String, basedOn parent: Theme, styles: [(kind: WidgetKind, style: WidgetStyle)]
    ) -> Theme {
        precondition(!available.contains(Theme(name: name)), "There is already a theme named \(name)")
        Runtime.shared.styles.define(name, basedOn: parent, styles: styles)
        return Theme(name: name)
    }

    /// Changes the look of every widget of a kind, in all themes.
    ///
    /// ```swift
    /// Theme.restyle(.table, with: WidgetStyle().rowHeight(28))
    /// ```
    public static func restyle(_ kind: WidgetKind, with style: WidgetStyle) {
        Runtime.shared.styles.restyle(kind, with: style)
    }
}

/// A kind of widget, for styling all of them at once.
public struct WidgetKind: Hashable, Sendable {
    let styleNames: [String]

    /// A ttk style, by name, such as `TSizegrip`.
    public static func named(_ name: String) -> WidgetKind { WidgetKind(styleNames: [name]) }

    private init(styleNames: [String]) { self.styleNames = styleNames }

    private static func oriented(_ name: String) -> WidgetKind {
        WidgetKind(styleNames: ["Horizontal." + name, "Vertical." + name])
    }

    /// Every widget, except where its own kind says otherwise.
    public static let all = named(".")
    /// ``Label``.
    public static let label = named("TLabel")
    /// ``Button``, except in the toolbar style.
    public static let button = named("TButton")
    /// ``Button`` in the toolbar style.
    public static let toolbarButton = named("Toolbutton")
    /// ``MenuButton``.
    public static let menuButton = named("TMenubutton")
    /// ``Checkbox``.
    public static let checkbox = named("TCheckbutton")
    /// ``RadioButton``.
    public static let radioButton = named("TRadiobutton")
    /// ``TextField``.
    public static let textField = named("TEntry")
    /// ``ComboBox`` and ``Picker``.
    public static let comboBox = named("TCombobox")
    /// ``Stepper``.
    public static let stepper = named("TSpinbox")
    /// ``Slider``.
    public static let slider = oriented("TScale")
    /// ``ProgressBar``.
    public static let progressBar = oriented("TProgressbar")
    /// The scroll bars of scrolling widgets.
    public static let scrollBar = oriented("TScrollbar")
    /// ``Table``.
    public static let table = named("Treeview")
    /// ``TabView``.
    public static let tabView = named("TNotebook")
    /// ``GroupBox``.
    public static let groupBox = named("TLabelframe")
    /// ``SplitView``.
    public static let splitView = named("TPanedwindow")
    /// ``VStack``, ``HStack``, ``Grid``, and ``Tab``.
    public static let container = named("TFrame")
    /// ``Divider``.
    public static let divider = oriented("TSeparator")

    /// The styles that Tk's own themes have settings for. Tk 8.6 can't list
    /// them.
    static let everyStyleName =
        [
            all, label, button, toolbarButton, menuButton, checkbox, radioButton, textField, comboBox,
            stepper, slider, progressBar, scrollBar, table, tabView, groupBox, splitView, container,
            divider,
        ].flatMap(\.styleNames) + [
            "TScale", "TProgressbar", "TScrollbar", "TSeparator", "TSizegrip", "Sash", "Horizontal.Sash",
            "Vertical.Sash", "Heading", "Treeview.Heading", "Treeview.Separator", "Tab", "TNotebook.Tab",
            "TLabelframe.Label", "ComboboxPopdownFrame", "Item", "Row", "Cell",
        ]
}
