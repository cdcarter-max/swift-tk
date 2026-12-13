/// Text or an image.
///
/// ```swift
/// Label("Total: \(items.count)", font: .title)
/// Label("Optional", font: .caption, color: .secondaryText)
/// ```
@MainActor
public final class Label: Widget {
    override class var command: String { "ttk::label" }

    /// The text. Use `\n` for a new line.
    public var text: String {
        get { option("-text", default: "") }
        set { setOption("-text", newValue) }
    }

    /// The font of the text.
    public var font: Font {
        get { option("-font", default: .body) }
        set { setOption("-font", newValue) }
    }

    /// The color of the text.
    public var textColor: Color {
        get { option("-foreground", default: .text) }
        set { setOption("-foreground", newValue) }
    }

    /// The image. It appears next to the text, if there is any.
    public var image: Image? {
        get { option("-image", default: ImageOption(image: nil)).image }
        set { setOption("-image", ImageOption(image: newValue)) }
    }

    /// The width at which text wraps, in pixels. By default, it doesn't.
    public var wrapWidth: Int? {
        get { option("-wraplength", default: 0) == 0 ? nil : option("-wraplength", default: 0) }
        set { setOption("-wraplength", newValue ?? 0) }
    }

    /// How to align text with several lines.
    public var lineAlignment: HorizontalAlignment {
        get { .init(tkSide: option("-justify", default: "left")) }
        set { setOption("-justify", newValue.tkSide) }
    }

    /// Creates a label with text.
    ///
    /// - Parameters:
    ///   - text: The text to show. Updates when its state changes.
    ///   - font: The font.
    ///   - color: The text color, or `nil` for the usual one.
    public init(
        _ text: @autoclosure @escaping @MainActor () -> String,
        font: Font = .body, color: Color? = nil
    ) {
        super.init()
        if font != .body { self.font = font }
        if let color { textColor = color }
        follow { [weak self] in self?.text = text() }
    }

    /// Creates a label with an image.
    public init(image: Image) {
        super.init()
        self.image = image
    }
}

extension HorizontalAlignment {
    var tkSide: String {
        switch self {
        case .leading: "left"
        case .center: "center"
        case .trailing: "right"
        }
    }

    init(tkSide: String) {
        self = tkSide == "right" ? .trailing : tkSide == "center" ? .center : .leading
    }
}
