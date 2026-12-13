/// A look for widgets: colors, borders, spacing, and even their structure.
///
/// Start with an empty style and add to it:
///
/// ```swift
/// extension WidgetStyle {
///     static let danger = WidgetStyle()
///         .foreground(.white)
///         .background(.red)
///         .background(.pink, when: .hover)
/// }
///
/// Button("Delete") { delete() }.style(.danger)
/// ```
///
/// Anything you don't set comes from the theme. To style every widget of a
/// kind, use ``Theme/restyle(_:with:)``. To make a whole theme, use
/// ``Theme/define(_:basedOn:styles:)``.
///
/// - Note: The ``Theme/aqua`` theme draws native controls, which ignore most
///   colors and borders. A button with a background color keeps its usual
///   colors there. Other themes follow the style closely.
/// - Note: Each different style you use stays in memory, so keep styles in
///   constants instead of making new ones all the time.
@MainActor
public struct WidgetStyle {
    struct Setting {
        let option: String
        let value: any TclRepresentable
        /// `nil` for a value that always applies.
        let condition: ControlState?
    }

    private(set) var settings: [Setting] = []
    private(set) var elements: [StyleElement]?
    private(set) var parts: [(part: Part, style: WidgetStyle)] = []

    /// Creates a style that looks like the theme.
    public init() {}

    // MARK: Colors

    /// Sets the color of the text.
    public func foreground(_ color: Color, when state: ControlState? = nil) -> Self {
        option("-foreground", color, when: state)
    }

    /// Sets the color behind the text. For the inside of a text field, use
    /// ``fieldBackground(_:when:)``.
    public func background(_ color: Color, when state: ControlState? = nil) -> Self {
        option("-background", color, when: state)
    }

    /// Sets the color inside a text field, combo box, or stepper, and of the
    /// empty part of a table.
    public func fieldBackground(_ color: Color, when state: ControlState? = nil) -> Self {
        option("-fieldbackground", color, when: state)
    }

    // MARK: Borders, spacing, and text

    /// Sets the color of the border. Only themes based on ``Theme/clam`` have
    /// one.
    public func borderColor(_ color: Color, when state: ControlState? = nil) -> Self {
        option("-bordercolor", color, when: state)
    }

    /// Sets the width of the border, in pixels.
    public func borderWidth(_ width: Int) -> Self { option("-borderwidth", width) }

    /// Sets the shape of the border.
    public func relief(_ relief: Relief, when state: ControlState? = nil) -> Self {
        option("-relief", relief.rawValue, when: state)
    }

    /// Sets the space around the content, in pixels.
    public func padding(horizontal: Int, vertical: Int) -> Self {
        option("-padding", [horizontal, vertical])
    }

    /// Sets the same space on all sides of the content, in pixels.
    public func padding(_ amount: Int) -> Self { padding(horizontal: amount, vertical: amount) }

    /// Sets the font. Text fields ignore this; use ``EntryControl/font``.
    public func font(_ font: Font, when state: ControlState? = nil) -> Self {
        option("-font", font, when: state)
    }

    /// Sets the height of table rows, in pixels.
    public func rowHeight(_ height: Int) -> Self { option("-rowheight", height) }

    // MARK: Everything else

    /// Sets any ttk style option, such as `-arrowsize`.
    ///
    /// Tk ignores options that a widget doesn't have.
    ///
    /// - Parameters:
    ///   - name: The name of the option, with the hyphen.
    ///   - value: The value.
    ///   - state: When to use the value, or `nil` for always. If several
    ///     states match, the one you added first wins.
    public func option(
        _ name: String, _ value: any TclRepresentable, when state: ControlState? = nil
    ) -> Self {
        var copy = self
        // An unconditional value replaces the last one.
        if state == nil { copy.settings.removeAll { $0.option == name && $0.condition == nil } }
        copy.settings.append(Setting(option: name, value: value, condition: state))
        return copy
    }

    /// Styles a part of the widget, such as the column titles of a table.
    ///
    /// ```swift
    /// WidgetStyle()
    ///     .rowHeight(28)
    ///     .part(.heading, WidgetStyle().font(.body.bold()))
    /// ```
    public func part(_ part: Part, _ style: WidgetStyle) -> Self {
        var copy = self
        copy.parts.append((part, style))
        return copy
    }

    /// Replaces the pieces the widget is drawn from. See ``StyleElement``.
    public func layout(@ListBuilder<StyleElement> _ elements: () -> [StyleElement]) -> Self {
        var copy = self
        copy.elements = elements()
        return copy
    }

    /// The shape of a border.
    public enum Relief: String, Sendable {
        /// No border.
        case flat
        /// Looks higher than its surroundings.
        case raised
        /// Looks lower than its surroundings.
        case sunken
        /// A plain line.
        case solid
        /// A carved line.
        case groove
        /// A raised line.
        case ridge
    }

    /// A part of a widget with a style of its own.
    public enum Part: String, Sendable {
        /// The column titles of a ``Table``.
        case heading = "Heading"
        /// The tabs of a ``TabView``.
        case tab = "Tab"
        /// The title of a ``GroupBox``.
        case title = "Label"
    }

    func removing(_ options: Set<String>) -> Self {
        var copy = self
        copy.settings.removeAll { options.contains($0.option) }
        return copy
    }

    /// Text that is the same for styles that look the same.
    var key: String {
        let settings = settings.map {
            "\($0.option)=\($0.value)/\($0.value.tclValue)@\($0.condition?.words.joined(separator: "+") ?? "")"
        }
        let parts = parts.map { "\($0.part.rawValue){\($0.style.key)}" }
        return "\(settings)\(parts)\(elements?.map(\.key) ?? [])"
    }
}

/// What a control is doing, for use in a ``WidgetStyle``.
///
/// Combine states with an array, and use `!` for the opposite:
///
/// ```swift
/// WidgetStyle().background(.blue, when: [.hover, !.pressed])
/// ```
public struct ControlState: Hashable, Sendable, ExpressibleByArrayLiteral {
    let words: [String]

    private init(words: [String]) { self.words = words }

    /// Combines states that must all apply.
    public init(arrayLiteral elements: ControlState...) { words = elements.flatMap(\.words) }

    /// The pointer is over the control.
    public static let hover = ControlState(words: ["active"])
    /// The mouse button is down on the control.
    public static let pressed = ControlState(words: ["pressed"])
    /// The control is disabled.
    public static let disabled = ControlState(words: ["disabled"])
    /// The control has keyboard focus.
    public static let focused = ControlState(words: ["focus"])
    /// The checkbox is on, or the row or tab is selected.
    public static let selected = ControlState(words: ["selected"])
    /// The control's window is in the background. Only macOS reports this.
    public static let inactiveWindow = ControlState(words: ["background"])
    /// The user can't type in the control. A ``Picker`` is always read-only.
    public static let readOnly = ControlState(words: ["readonly"])

    /// The opposite of a single state.
    ///
    /// - Precondition: `state` isn't a combination.
    public static prefix func ! (state: ControlState) -> ControlState {
        precondition(state.words.count == 1, "Only a single state has an opposite")
        let word = state.words[0]
        return ControlState(words: [word.hasPrefix("!") ? String(word.dropFirst()) : "!" + word])
    }
}

/// A piece that a widget is drawn from, such as its border or its text.
///
/// Use these in ``WidgetStyle/layout(_:)`` to change how a widget is built.
/// This button has an image for its background, with the corners kept intact
/// when it stretches:
///
/// ```swift
/// WidgetStyle().layout {
///     StyleElement(image: normal, states: [(.pressed, pressed)], border: 8) {
///         StyleElement("Button.padding") {
///             StyleElement("Button.label")
///         }
///     }
/// }
/// ```
///
/// The names come from Tk. `Tcl.call("ttk::style", "layout", "TButton")`
/// returns the ones a button uses.
@MainActor
public struct StyleElement {
    struct ImageSource {
        let image: Image
        let states: [(state: ControlState, image: Image)]
        let border: Int
        let padding: Int?
    }

    private static var counter = 0

    let name: String
    let imageSource: ImageSource?
    private let side: Edges
    private let fill: Axis.Set
    private let expands: Bool
    private let children: [StyleElement]

    /// Creates an element from the theme.
    ///
    /// - Parameters:
    ///   - name: Tk's name for the element, such as `Button.label`.
    ///   - side: The edge to place it at. By default, it takes all the space.
    ///   - fill: The directions to stretch in.
    ///   - expands: Whether it takes space that nothing else needs.
    ///   - children: The elements inside it.
    public init(
        _ name: String, side: Edges = .all, fill: Axis.Set = .both, expands: Bool = false,
        @ListBuilder<StyleElement> children: () -> [StyleElement] = { [] }
    ) {
        self.name = name
        imageSource = nil
        self.side = side
        self.fill = fill
        self.expands = expands
        self.children = children()
    }

    /// Creates an element that draws an image.
    ///
    /// - Parameters:
    ///   - image: The usual image.
    ///   - states: Images for certain states. The first match wins.
    ///   - border: The width of the edges that don't stretch, in pixels.
    ///   - padding: The space around the children, in pixels. The same as
    ///     `border` by default.
    ///   - side: The edge to place it at. By default, it takes all the space.
    ///   - fill: The directions to stretch in.
    ///   - expands: Whether it takes space that nothing else needs.
    ///   - children: The elements inside it.
    public init(
        image: Image, states: [(state: ControlState, image: Image)] = [],
        border: Int = 0, padding: Int? = nil,
        side: Edges = .all, fill: Axis.Set = .both, expands: Bool = false,
        @ListBuilder<StyleElement> children: () -> [StyleElement] = { [] }
    ) {
        StyleElement.counter += 1
        name = "SwiftTkImage\(StyleElement.counter)"
        imageSource = ImageSource(image: image, states: states, border: border, padding: padding)
        self.side = side
        self.fill = fill
        self.expands = expands
        self.children = children()
    }

    /// The layout in Tk's notation.
    var layoutWords: [TclValue] {
        var options: [TclValue] = []
        let sides: [(Edges, String)] = [(.top, "top"), (.bottom, "bottom"), (.leading, "left"), (.trailing, "right")]
        if let side = sides.first(where: { $0.0 == side }) { options += [.string("-side"), .string(side.1)] }
        let sticky = (fill.contains(.vertical) ? "ns" : "") + (fill.contains(.horizontal) ? "ew" : "")
        options += [.string("-sticky"), .string(sticky)]
        if expands { options += [.string("-expand"), .int(1)] }
        if !children.isEmpty { options += [.string("-children"), .list(children.flatMap(\.layoutWords))] }
        return [.string(name)] + options
    }

    var key: String { "\(layoutWords)" }

    /// This element and everything inside it.
    var flattened: [StyleElement] { [self] + children.flatMap(\.flattened) }
}
