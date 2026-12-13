/// The icon, colors, and font of a row in a ``Table``.
///
/// Anything you leave out looks as usual. See ``Table/rowStyle(_:)``.
///
/// All rows have the same height. For large icons or fonts, make them taller
/// with ``WidgetStyle/rowHeight(_:)``.
public struct RowStyle: Sendable {
    /// An image before the text of the first column, such as 16 by 16
    /// pixels.
    public var icon: Image?
    /// The text color.
    public var color: Color?
    /// The color behind the text.
    public var background: Color?
    /// The font.
    public var font: Font?

    /// Creates a row style.
    public init(icon: Image? = nil, color: Color? = nil, background: Color? = nil, font: Font? = nil) {
        self.icon = icon
        self.color = color
        self.background = background
        self.font = font
    }

    /// The part of a style that Tk keeps in a tag.
    struct Look: Hashable {
        var color: Color?
        var background: Color?
        var font: Font?

        static let plain = Look()

        /// Includes the missing parts, so that a reused tag forgets its old look.
        @MainActor var options: [any TclRepresentable] {
            [
                "-foreground", color?.tclValue ?? .string(""),
                "-background", background?.tclValue ?? .string(""),
                "-font", font?.tclValue ?? .string(""),
            ]
        }
    }

    var look: Look { Look(color: color, background: background, font: font) }
}
