/// The look of part of the text in a ``TextEditor``.
///
/// ```swift
/// let warning = TextStyle(color: .red, isUnderlined: true)
/// let quote = TextStyle(indent: 24, paragraphSpacing: 8)
/// ```
///
/// Where styles overlap, the one you applied last wins. Anything it leaves
/// out still comes from the others.
///
/// Alignment, indents, and spacing apply to whole lines, and come from the
/// first character of each line.
public struct TextStyle: Hashable, Sendable {
    /// The text color, or `nil` for the usual one.
    public var color: Color?
    /// The color behind the text, or `nil` for the usual one.
    public var background: Color?
    /// The font, or `nil` for the usual one.
    public var font: Font?
    /// Whether the text is underlined.
    public var isUnderlined: Bool
    /// Whether the text has a line through it.
    public var isStruckThrough: Bool
    /// How far to raise the text, in pixels. Negative numbers lower it.
    public var baselineOffset: Int?
    /// How to align lines.
    public var alignment: HorizontalAlignment?
    /// The space to the left of each line, in pixels.
    public var indent: Int?
    /// The space to the left of a paragraph's first line, if it's different
    /// from ``indent``.
    public var firstLineIndent: Int?
    /// The space to the right of each line, in pixels.
    public var trailingIndent: Int?
    /// Extra space between the lines of a wrapped paragraph, in pixels.
    public var lineSpacing: Int?
    /// Extra space above each paragraph, in pixels.
    public var spacingBefore: Int?
    /// Extra space below each paragraph, in pixels.
    public var paragraphSpacing: Int?

    /// Creates a style. Anything you leave out stays as it is.
    public init(
        color: Color? = nil, background: Color? = nil, font: Font? = nil, isUnderlined: Bool = false,
        isStruckThrough: Bool = false, baselineOffset: Int? = nil,
        alignment: HorizontalAlignment? = nil,
        indent: Int? = nil, firstLineIndent: Int? = nil, trailingIndent: Int? = nil,
        lineSpacing: Int? = nil, spacingBefore: Int? = nil, paragraphSpacing: Int? = nil
    ) {
        self.color = color
        self.background = background
        self.font = font
        self.isUnderlined = isUnderlined
        self.isStruckThrough = isStruckThrough
        self.baselineOffset = baselineOffset
        self.alignment = alignment
        self.indent = indent
        self.firstLineIndent = firstLineIndent
        self.trailingIndent = trailingIndent
        self.lineSpacing = lineSpacing
        self.spacingBefore = spacingBefore
        self.paragraphSpacing = paragraphSpacing
    }

    /// The usual look of a link.
    public static let link = TextStyle(color: .accent, isUnderlined: true)

    var options: [any TclRepresentable] {
        var options: [any TclRepresentable] = []
        func add(_ name: String, _ value: (any TclRepresentable)?) {
            if let value { options += [name, value] }
        }
        add("-foreground", color)
        add("-background", background)
        add("-font", font)
        if isUnderlined { add("-underline", true) }
        if isStruckThrough { add("-overstrike", true) }
        add("-offset", baselineOffset)
        add("-justify", alignment?.tkSide)
        add("-lmargin1", firstLineIndent ?? indent)
        add("-lmargin2", indent)
        add("-rmargin", trailingIndent)
        add("-spacing1", spacingBefore)
        add("-spacing2", lineSpacing)
        add("-spacing3", paragraphSpacing)
        return options
    }
}
