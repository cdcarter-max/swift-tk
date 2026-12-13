/// An area for editing longer text, with scrolling and undo.
///
/// ```swift
/// @State var notes = ""
///
/// TextEditor($notes, lines: 8)
/// ```
///
/// Use ``apply(_:to:)`` to change the look of part of the text:
///
/// ```swift
/// let editor = TextEditor($notes)
/// if let range = editor.text.range(of: "TODO") {
///     editor.apply(TextStyle(color: .red), to: range)
/// }
/// ```
@MainActor
public final class TextEditor: ScrollingWidget {
    /// What to do with lines that don't fit.
    public enum Wrapping: String, Sendable {
        /// Wrap between words.
        case word
        /// Wrap anywhere.
        case character = "char"
        /// Don't wrap.
        case none
    }

    override class var command: String { "text" }

    private let value: Binding<String>
    /// The text in the Tk widget, as of the last update.
    private var shownText: String?
    private var styles: [(range: Range<String.Index>, style: TextStyle)] = []

    /// All the text.
    public var text: String {
        get { value.wrappedValue }
        set { value.wrappedValue = newValue }
    }

    /// The font. Use ``apply(_:to:)`` to change it for part of the text.
    public var font: Font {
        get { option("-font", default: .text) }
        set { setOption("-font", newValue) }
    }

    /// What to do with lines that don't fit.
    public var wrapping: Wrapping {
        get { Wrapping(rawValue: option("-wrap", default: "word")) ?? .word }
        set { setOption("-wrap", newValue.rawValue) }
    }

    /// Whether the user can change the text. They can always select and copy
    /// it.
    public var isEditable = true {
        didSet { updateEnabled() }
    }

    /// Creates a text editor.
    ///
    /// - Parameters:
    ///   - text: The text to edit.
    ///   - columns: The preferred width, in average characters.
    ///   - lines: The preferred height, in lines.
    public init(_ text: Binding<String>, columns: Int = 60, lines: Int = 12) {
        value = text
        super.init(scrollBars: .vertical)
        setOption("-width", columns)
        setOption("-height", lines)
        setOption("-wrap", Wrapping.word.rawValue)
        setOption("-font", Font.text)
        setOption("-undo", true)
        setOption("-padx", 6)
        setOption("-pady", 6)
        setOption("-borderwidth", 0)
        setOption("-highlightthickness", 0)
        follow { [weak self] in self?.show(text.wrappedValue) }
    }

    /// Inserts text at the cursor, replacing any selected text.
    public func insert(_ newText: String) {
        guard let corePath else {
            text += newText
            return
        }
        withEditing {
            if hasSelection { tk.run(corePath, "delete", "sel.first", "sel.last") }
            tk.run(corePath, "insert", "insert", newText)
        }
        pullTextFromTk()
    }

    /// The selected text, or an empty string.
    public var selectedText: String {
        guard let corePath, hasSelection else { return "" }
        return tk.run(corePath, "get", "sel.first", "sel.last").string
    }

    /// Scrolls to the end.
    public func scrollToEnd() { if let corePath { tk.run(corePath, "see", "end") } }

    // MARK: Styles

    /// Changes the look of part of the text, until you call ``clearStyles()``
    /// or replace the text.
    ///
    /// `range` must be a valid range of ``text``.
    public func apply(_ style: TextStyle, to range: Range<String.Index>) {
        styles.append((range, style))
        showStyle(at: styles.count - 1)
    }

    /// Removes all styles.
    public func clearStyles() {
        if let corePath {
            for index in styles.indices { tk.run(corePath, "tag", "delete", "style\(index)") }
        }
        styles = []
    }

    private func showStyle(at index: Int) {
        guard let corePath else { return }
        let (range, style) = styles[index]
        let tag = "style\(index)"
        tk.run(words: [corePath, "tag", "configure", tag] + style.options)
        tk.run(corePath, "tag", "add", tag, tkIndex(range.lowerBound), tkIndex(range.upperBound))
        tk.run(corePath, "tag", "raise", "sel")
    }

    private func tkIndex(_ index: String.Index) -> String {
        let prefix = (shownText ?? text)[..<index]
        // Tcl 8.6 counts UTF-16 units, later versions whole characters.
        let count = tclMajorVersion >= 9 ? prefix.unicodeScalars.count : prefix.utf16.count
        return "1.0 + \(count) indices"
    }

    // MARK: Keeping Tk and Swift in step

    private var hasSelection: Bool {
        corePath.map { !tk.run($0, "tag", "ranges", "sel").list.isEmpty } ?? false
    }

    /// Replaces Tk's text with the text from the binding.
    private func show(_ text: String) {
        guard let corePath, text != shownText else { return }
        clearStyles()
        withEditing {
            tk.run(corePath, "delete", "1.0", "end")
            tk.run(corePath, "insert", "1.0", text)
            tk.run(corePath, "mark", "set", "insert", "1.0")
        }
        tk.run(corePath, "edit", "reset")
        tk.run(corePath, "edit", "modified", false)
        shownText = text
    }

    /// Copies Tk's text to the binding.
    private func pullTextFromTk() {
        guard let corePath, tk.run(corePath, "edit", "modified").bool else { return }
        // Tk always adds a final newline of its own.
        let text = tk.run(corePath, "get", "1.0", "end-1c").string
        tk.run(corePath, "edit", "modified", false)
        guard text != shownText else { return }
        shownText = text
        value.wrappedValue = text
    }

    /// Runs `body` with editing allowed. Tk also blocks our own changes to a
    /// read-only widget.
    private func withEditing(_ body: () -> Void) {
        guard let corePath else { return }
        tk.run(corePath, "configure", "-state", "normal")
        body()
        updateEnabled()
    }

    override func didRealize() {
        super.didRealize()
        guard let corePath else { return }
        tk.letWindowHandleKeysFirst(corePath)
        shownText = nil
        let savedStyles = styles
        show(Effect.untracked { text })
        for (range, style) in savedStyles { apply(style, to: range) }
        let script = RawEvent.script(for: { [weak self] _ in self?.pullTextFromTk(); return false }, in: callbacks)
        tk.run("bind", corePath, "<<Modified>>", script)
    }

    override func updateEnabled() {
        guard let corePath else { return }
        tk.run(corePath, "configure", "-state", isEditable && shouldBeEnabled ? "normal" : "disabled")
    }
}

/// A color, background, font, or underline for part of a ``TextEditor``'s
/// text.
///
/// Anything you leave out stays the same.
public struct TextStyle: Sendable {
    /// The color of the text.
    public var color: Color?
    /// The color behind the text.
    public var background: Color?
    /// The font of the text.
    public var font: Font?
    /// Whether the text is underlined.
    public var isUnderlined: Bool

    /// Creates a style. Leave out whatever shouldn't change.
    public init(color: Color? = nil, background: Color? = nil, font: Font? = nil, isUnderlined: Bool = false) {
        self.color = color
        self.background = background
        self.font = font
        self.isUnderlined = isUnderlined
    }

    var options: [any TclRepresentable] {
        var options: [any TclRepresentable] = ["-underline", isUnderlined]
        if let color { options += ["-foreground", color] }
        if let background { options += ["-background", background] }
        if let font { options += ["-font", font] }
        return options
    }
}
