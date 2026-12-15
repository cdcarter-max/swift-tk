import Foundation

/// Text or an image.
///
/// ```swift
/// Label("Total: \(items.count)", font: .title)
/// Label("Optional", font: .caption, color: .secondaryText)
/// ```
///
/// Use an `AttributedString` for text with several styles, or with links:
///
/// ```swift
/// var terms = AttributedString("I agree to the terms")
/// if let range = terms.range(of: "terms") {
///     terms[range].link = URL(string: "https://example.com/terms")
/// }
/// Label(terms)
/// ```
@MainActor
public final class Label: Widget {
    override class var command: String { "ttk::label" }

    /// The text. Use `\n` for a new line. Setting it removes any styles.
    public var text: String {
        get { option("-text", default: "") }
        set {
            styledText = nil
            setOption("-text", newValue)
        }
    }

    /// The text with its styles. See `AttributeScopes.SwiftTkAttributes` for what you can
    /// use.
    public var attributedText: AttributedString {
        get { styledText ?? AttributedString(text) }
        set {
            styledText = newValue
            setOption("-text", newValue.plainText)
        }
    }

    /// Set only if the label was given an attributed string. A ttk label has a
    /// single style, so Tk's text widget shows these.
    private var styledText: AttributedString? {
        didSet { Effect.untracked { needsTextWidget = styledText != nil } }
    }
    @State private var needsTextWidget = false
    /// What's on screen now. It can lag behind `needsTextWidget`.
    private var hasTextWidget = false

    private var linkAction: @MainActor (URL) -> Void = Desktop.openLink
    private let linkCallbacks = CallbackBag()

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
        followKind()
    }

    /// Creates a label with styled text.
    ///
    /// - Parameters:
    ///   - text: The text to show. Updates when its state changes.
    ///   - font: The font of text that doesn't have one.
    ///   - color: The color of text that doesn't have one, or `nil` for the
    ///     usual one.
    ///   - wrapWidth: The width at which text wraps, in pixels. By default, it
    ///     doesn't.
    ///
    /// A ``WidgetStyle`` has no effect on this kind of label.
    @_disfavoredOverload
    public init(
        _ text: @autoclosure @escaping @MainActor () -> AttributedString,
        font: Font = .body, color: Color? = nil, wrapWidth: Int? = nil
    ) {
        super.init()
        if font != .body { self.font = font }
        if let color { textColor = color }
        if let wrapWidth { self.wrapWidth = wrapWidth }
        follow { [weak self] in self?.attributedText = text() }
        followKind()
    }

    /// Creates a label with an image.
    public init(image: Image) {
        super.init()
        self.image = image
        followKind()
    }

    /// Chooses what happens when the user clicks a link in the text.
    ///
    /// By default, web and email links open in their usual apps, and other
    /// links do nothing.
    ///
    /// ```swift
    /// Label(helpText).onOpenLink { url in showHelp(for: url) }
    /// ```
    @discardableResult
    public func onOpenLink(_ action: @escaping @MainActor (URL) -> Void) -> Self {
        linkAction = action
        return self
    }

    // MARK: Styled text in Tk

    /// Switches to the right Tk widget if the label gets another kind of text.
    private func followKind() {
        follow { [weak self] in
            guard let self else { return }
            let needsTextWidget = self.needsTextWidget
            if self.isRealized, self.hasTextWidget != needsTextWidget { Effect.untracked { self.recreate() } }
        }
    }

    override var isThemed: Bool { !hasTextWidget }

    override func createWindow(at path: String) -> String {
        hasTextWidget = styledText != nil
        guard hasTextWidget else { return super.createWindow(at: path) }
        // The frame has the size of the text, which Tk itself can give only in whole
        // characters.
        let core = path + ".core"
        tk.run("ttk::frame", path)
        tk.run(
            "text", core, "-borderwidth", 0, "-highlightthickness", 0, "-padx", 0, "-pady", 0,
            "-takefocus", false, "-cursor", usualCursor, "-state", "disabled")
        return core
    }

    override func didRealize() {
        super.didRealize()
        guard hasTextWidget, let corePath else { return }
        // Without these, the user can't select or scroll the text.
        tk.run("bindtags", corePath, tk.run("bindtags", corePath).list.filter { $0 != "Text" })
        // Tk knows the height once the text has its width.
        let script = RawEvent.script(for: { [weak self] _ in self?.fitHeight(); return false }, in: callbacks)
        tk.run("bind", corePath, "<Configure>", "+" + script)
        showStyledText()
    }

    override func tearDown() {
        linkCallbacks.removeAll()
        super.tearDown()
    }

    override func applyOption(_ name: String, _ value: any TclRepresentable) {
        if !hasTextWidget { return super.applyOption(name, value) }
        if name == "-cursor" {
            if let corePath { tk.run(corePath, "configure", name, usualCursor) }
        } else {
            showStyledText()
        }
    }

    override func themeDidChange() { hasTextWidget ? showStyledText() : super.themeDidChange() }
    override func updateEnabled() { hasTextWidget ? showStyledText() : super.updateEnabled() }

    private var usualCursor: String { cursor?.tkName ?? "arrow" }

    /// The color of text without one, the same as in a ttk label.
    private var usualTextColor: any TclRepresentable {
        if let color: Color = option("-foreground", default: nil) { return color }
        return Theme.current == .aqua ? "systemLabelColor" : Color.text
    }

    /// The color around the label. On macOS, each tab view and group box is a
    /// bit darker than what it's in.
    private var surroundingColor: any TclRepresentable {
        guard Theme.current == .aqua else { return Color.windowBackground }
        let containers = sequence(first: self as Widget, next: \.parent)
        let depth = containers.reduce(0) { $0 + ($1 is TabView || $1 is GroupBox ? 1 : 0) }
        // Tk's named colors get darker faster than its containers do: by 8 each time
        // instead of 5. Take the closest.
        let number = min((depth * 5 + 4) / 8, 7)
        return "systemWindowBackgroundColor" + (number == 0 ? "" : "\(number)")
    }

    private func showStyledText() {
        guard let corePath, let path, let styledText else { return }
        let isEnabled = shouldBeEnabled
        tk.run(
            corePath, "configure", "-state", "normal", "-font", font, "-background", surroundingColor,
            "-foreground", isEnabled ? usualTextColor : Color.secondaryText,
            "-wrap", wrapWidth == nil ? "none" : "word", "-cursor", usualCursor)
        tk.run(corePath, "delete", "1.0", "end")
        linkCallbacks.removeAll()
        let allText = "swifttk_all"
        let oldTags = tk.run(corePath, "tag", "names").list.filter { $0.hasPrefix("swifttk_") }
        if !oldTags.isEmpty { tk.run(words: [corePath, "tag", "delete"] + oldTags) }
        tk.run(corePath, "tag", "configure", allText, "-justify", lineAlignment.tkSide)

        let runs = styledText.styledRuns(font: font)
        var tags: [StyledRun.Look: String] = [:]
        for run in runs {
            let tag = tags[run.look] ?? "swifttk_look\(tags.count)"
            if tags.updateValue(tag, forKey: run.look) == nil { configure(tag, for: run.look, isEnabled: isEnabled) }
            tk.run(corePath, "insert", "end", run.text, [allText, tag])
        }
        if let image {
            tk.run(corePath, "image", "create", "1.0", "-image", image, "-padx", runs.isEmpty ? 0 : 2)
            tk.run(corePath, "tag", "add", allText, "1.0")
        }
        tk.run(corePath, "configure", "-state", "disabled")

        let imageWidth = image.map { $0.size.width + 4 } ?? 0
        let naturalWidth = Int((runs.naturalWidth(font: font) + imageWidth).rounded(.up)) + 1
        let width = max(1, min(naturalWidth, wrapWidth ?? .max))
        tk.run(path, "configure", "-width", width)
        tk.run("place", corePath, "-x", 0, "-y", 0, "-width", width, "-relheight", 1)
        fitHeight()
    }

    private func configure(_ tag: String, for look: StyledRun.Look, isEnabled: Bool) {
        guard let corePath else { return }
        var style = look.style
        if !isEnabled { style.color = nil }
        tk.run(words: [corePath, "tag", "configure", tag] + style.options)
        guard let link = look.link, isEnabled else { return }
        func bind(_ sequence: String, _ action: @escaping @MainActor (Label) -> Void) {
            let script = RawEvent.script(
                for: { [weak self] _ in self.map(action); return false }, in: linkCallbacks)
            tk.run(corePath, "tag", "bind", tag, sequence, script)
        }
        bind("<Button-1>") { $0.linkAction(link) }
        bind("<Enter>") { $0.showCursor(Cursor.pointingHand.tkName) }
        bind("<Leave>") { $0.showCursor($0.usualCursor) }
    }

    private func showCursor(_ name: String) { if let corePath { tk.run(corePath, "configure", "-cursor", name) } }

    private func fitHeight() {
        guard let corePath, let path else { return }
        let height = max(1, tk.run(corePath, "count", "-update", "-ypixels", "1.0", "end").int)
        if tk.run(path, "cget", "-height").int != height { tk.run(path, "configure", "-height", height) }
    }
}

extension [StyledRun] {
    /// Returns the width of the longest line if nothing wraps, in pixels.
    @MainActor
    fileprivate func naturalWidth(font: Font) -> Double {
        var widest = 0.0, width = 0.0, margin = 0.0
        var isAtLineStart = true
        lazy var tabWidth = 8 * font.width(of: "0")
        for run in self {
            let style = run.look.style
            for (lineIndex, line) in run.text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                if lineIndex > 0 {
                    widest = Swift.max(widest, width + margin)
                    (width, margin, isAtLineStart) = (0, 0, true)
                }
                if line.isEmpty { continue }
                if isAtLineStart {
                    width = Double(style.firstLineIndent ?? style.indent ?? 0)
                    margin = Double(style.trailingIndent ?? 0)
                    isAtLineStart = false
                }
                for (tabIndex, part) in line.split(separator: "\t", omittingEmptySubsequences: false).enumerated() {
                    if tabIndex > 0 { width = ((width / tabWidth).rounded(.down) + 1) * tabWidth }
                    if !part.isEmpty { width += (style.font ?? font).width(of: String(part)) }
                }
            }
        }
        return Swift.max(widest, width + margin)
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
