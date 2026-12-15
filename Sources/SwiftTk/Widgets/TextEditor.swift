import Foundation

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
///
/// To let the user edit styled text, and to save the styles, bind the editor to
/// an `AttributedString` instead:
///
/// ```swift
/// @State var notes = AttributedString("")
///
/// TextEditor($notes)
/// ```
///
/// Use ``insertionPoint`` and ``selectedRange`` to work with the cursor,
/// ``addLink(_:style:action:)`` to make text clickable, and
/// ``embed(_:at:)-(Widget,_)`` to put widgets and images between the words.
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
    /// Styles and links, with the later ones on top.
    private var marks: [TextMark] = []
    /// Widgets and images, in the order they appear.
    private var embeds: [TextEmbed] = []
    private var lastID = 0
    private let linkCallbacks = CallbackBag()

    /// The text with its attributes, if that's what the editor edits.
    private var styledValue: Binding<AttributedString>?
    /// The attributes that Tk shows, or `nil` if they have to be shown again.
    private var shownStyledText: AttributedString?
    /// The Tk tags for those attributes.
    private var attributeTags: [String] = []
    private let attributeCallbacks = CallbackBag()
    private var linkAction: @MainActor (URL) -> Void = Desktop.openLink

    /// The cursor and selection while the editor is off screen.
    private var savedInsertion: Int?
    private var savedSelection: Range<Int>?
    /// The text that marks and embeds belong to while the editor is off
    /// screen.
    private var offScreenText: String?

    private let selectionObservers = ObserverList()
    private var selectionHandlers: [@MainActor (TextEditor) -> Void] = []
    /// The cursor and selection as Tk last described them.
    private var lastSelection: [String] = []

    /// All the text.
    public var text: String {
        get { value.wrappedValue }
        set { value.wrappedValue = newValue }
    }

    /// The font. Use ``apply(_:to:)`` to change it for part of the text.
    public var font: Font {
        get { option("-font", default: .text) }
        set {
            setOption("-font", newValue)
            // Bold and italics build on this font.
            showAttributes(again: true)
        }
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
        setOption("-background", Color.textBackground)
        setOption("-foreground", Color.text)
        setOption("-insertbackground", Color.text)
        setOption("-undo", true)
        setOption("-padx", 6)
        setOption("-pady", 6)
        setOption("-borderwidth", 0)
        setOption("-highlightthickness", 0)
        follow { [weak self] in self?.show(text.wrappedValue) }
    }

    /// Creates an editor for text with styles and links.
    ///
    /// ```swift
    /// @State var notes = AttributedString("Buy milk")
    ///
    /// let editor = TextEditor($notes)
    /// Button("Bold") {
    ///     guard let selection = editor.selectedRange,
    ///         let range = Range(selection, in: notes)
    ///     else { return }
    ///     notes[range].isBold = true
    /// }
    /// ```
    ///
    /// New text gets the attributes of the text before it. Undo brings back
    /// deleted text, but not the attributes it had.
    ///
    /// See `AttributeScopes.SwiftTkAttributes` for the attributes you can use.
    /// The editor keeps any others, but doesn't show them.
    ///
    /// - Parameters:
    ///   - text: The text to edit.
    ///   - columns: The preferred width, in average characters.
    ///   - lines: The preferred height, in lines.
    public convenience init(_ text: Binding<AttributedString>, columns: Int = 60, lines: Int = 12) {
        // The base class needs the binding before `self` exists.
        let cursor = CursorSource()
        self.init(
            Binding<String>(
                get: { text.wrappedValue.plainText },
                set: { newText in
                    var styledText = text.wrappedValue
                    styledText.updateText(to: newText, cursor: cursor.editor?.cursorOffset)
                    text.wrappedValue = styledText
                }),
            columns: columns, lines: lines)
        cursor.editor = self
        styledValue = text
        follow { [weak self] in
            _ = text.wrappedValue
            self?.showAttributes()
        }
    }

    // MARK: Editing

    /// Inserts text at the cursor, replacing any selected text.
    public func insert(_ newText: String) {
        guard let corePath else { return insertOffScreen(newText) }
        sync()
        withEditing {
            if hasSelection { tk.run(corePath, "delete", "sel.first", "sel.last") }
            tk.run(corePath, "insert", "insert", newText)
        }
        pullTextFromTk()
        checkSelection()
    }

    /// Inserts styled text at the cursor, replacing any selected text.
    ///
    /// If the editor is bound to a `String`, the styles stay until you call
    /// ``clearStyles()`` or replace the text.
    @_disfavoredOverload
    public func insert(_ newText: AttributedString) {
        insert(newText.plainText)
        Effect.untracked {
            let length = newText.unicodeScalars.count
            let end = cursorOffset
            guard length > 0, end >= length else { return }
            if let styledValue {
                var text = styledValue.wrappedValue
                text.replaceSubrange(text.range(atScalars: end - length..<end), with: newText)
                styledValue.wrappedValue = text
                showAttributes()
                return
            }
            for run in newText.styledRuns(font: font) where run.look != .plain {
                let start = end - length
                let range = currentText.range(
                    atScalars: start + run.range.lowerBound..<start + run.range.upperBound)
                if let link = run.look.link {
                    addLink(range, style: run.look.style) { [weak self] in self?.linkAction(link) }
                } else {
                    apply(run.look.style, to: range)
                }
            }
        }
    }

    /// The position of the cursor, in Unicode scalars.
    private var cursorOffset: Int {
        guard let corePath else { return savedInsertion ?? text.unicodeScalars.count }
        return offset(ofTkIndex: "insert", in: corePath)
    }

    private func insertOffScreen(_ newText: String) {
        keepOffScreenText()
        var scalars = text.unicodeScalars
        let length = scalars.count
        let target = (savedSelection ?? savedInsertion.map { $0..<$0 } ?? length..<length)
            .clamped(to: 0..<length)
        let start = scalars.index(scalars.startIndex, offsetBy: target.lowerBound)
        let end = scalars.index(start, offsetBy: target.count)
        scalars.replaceSubrange(start..<end, with: newText.unicodeScalars)

        // Move everything after the change along with the text.
        let added = newText.unicodeScalars.count
        func movedStart(_ offset: Int) -> Int {
            offset < target.lowerBound ? offset : max(offset, target.upperBound) + added - target.count
        }
        func movedEnd(_ offset: Int) -> Int {
            offset <= target.upperBound ? min(offset, target.lowerBound) : offset + added - target.count
        }
        for index in marks.indices {
            marks[index].ranges = marks[index].ranges.map { range in
                let start = movedStart(range.lowerBound)
                return start..<max(start, movedEnd(range.upperBound))
            }
        }
        for embed in embeds { embed.offset = movedEnd(embed.offset) }
        if savedInsertion != nil { savedInsertion = target.lowerBound + added }
        savedSelection = nil
        offScreenText = String(scalars)
        text = String(scalars)
        checkSelection()
    }

    // MARK: Cursor and selection

    /// Where the cursor is. Setting it clears the selection.
    ///
    /// ```swift
    /// editor.insertionPoint = editor.text.endIndex
    /// editor.focus()
    /// ```
    ///
    /// Widgets that use this update when the cursor moves. A position outside
    /// the text moves to the nearest end.
    public var insertionPoint: String.Index {
        get {
            selectionObservers.track()
            return Effect.untracked {
                sync()
                guard let corePath else { return text.index(atScalar: savedInsertion ?? 0) }
                return currentText.index(atScalar: offset(ofTkIndex: "insert", in: corePath))
            }
        }
        set { select(newValue..<newValue) }
    }

    /// The selected part of the text, or `nil` if nothing is selected.
    /// Setting it moves the cursor to the end of the range.
    ///
    /// ```swift
    /// if let match = editor.text.range(of: "TODO") {
    ///     editor.selectedRange = match
    ///     editor.scroll(to: match)
    /// }
    /// ```
    ///
    /// Widgets that use this update when the selection changes. A range that
    /// goes past the text is shortened.
    public var selectedRange: Range<String.Index>? {
        get {
            selectionObservers.track()
            return Effect.untracked {
                sync()
                guard let range = selectedOffsets, !range.isEmpty else { return nil }
                return currentText.range(atScalars: range)
            }
        }
        set {
            let range = newValue ?? { let cursor = Effect.untracked { insertionPoint }; return cursor..<cursor }()
            select(range)
        }
    }

    /// The selected text, or an empty string.
    public var selectedText: String {
        selectedRange.map { range in Effect.untracked { String(currentText[range]) } } ?? ""
    }

    /// Runs an action when the cursor or the selection moves.
    ///
    /// ```swift
    /// editor.onSelectionChange { editor in
    ///     boldButton.isEnabled = editor.selectedRange != nil
    /// }
    /// ```
    @discardableResult
    public func onSelectionChange(_ action: @escaping @MainActor (TextEditor) -> Void) -> Self {
        selectionHandlers.append(action)
        return self
    }

    /// Selects all the text.
    public func selectAll() {
        Effect.untracked {
            sync()
            select(currentText.startIndex..<currentText.endIndex)
        }
    }

    private func select(_ range: Range<String.Index>) {
        Effect.untracked {
            sync()
            let range = currentText.scalarOffsets(of: range)
            if let corePath {
                let end = tkIndex(range.upperBound, afterEmbeds: true)
                tk.run(corePath, "tag", "remove", "sel", "1.0", "end")
                tk.run(corePath, "mark", "set", "insert", end)
                if !range.isEmpty {
                    let start = tkIndex(range.lowerBound)
                    tk.run(corePath, "tag", "add", "sel", start, end)
                    // Shift-click and Shift-arrow extend the selection from here.
                    tk.run(corePath, "mark", "set", tk.run("tk::TextAnchor", corePath).string, start)
                }
            } else {
                savedInsertion = range.upperBound
                savedSelection = range.isEmpty ? nil : range
            }
            checkSelection()
        }
    }

    private var hasSelection: Bool {
        corePath.map { !tk.run($0, "tag", "ranges", "sel").list.isEmpty } ?? false
    }

    private var selectedOffsets: Range<Int>? {
        guard let corePath else { return savedSelection?.clamped(to: 0..<text.unicodeScalars.count) }
        let bounds = tk.run(corePath, "tag", "ranges", "sel").list
        guard let first = bounds.first, let last = bounds.last else { return nil }
        return offset(ofTkIndex: first, in: corePath)..<offset(ofTkIndex: last, in: corePath)
    }

    /// The cursor and selection in a form that's quick to get and compare.
    private var rawSelection: [String] {
        guard let corePath else { return ["\(savedInsertion ?? 0)", "\(savedSelection ?? 0..<0)"] }
        return [tk.run(corePath, "index", "insert").string] + tk.run(corePath, "tag", "ranges", "sel").list
    }

    /// Reports the cursor and selection if they moved.
    private func checkSelection() {
        let selection = rawSelection
        guard selection != lastSelection else { return }
        lastSelection = selection
        selectionObservers.notify()
        Effect.untracked { for handler in selectionHandlers { handler(self) } }
    }

    // MARK: Scrolling

    /// Scrolls to the end.
    public func scrollToEnd() {
        guard let corePath else { return }
        Effect.untracked { sync() }
        tk.run(corePath, "see", "end")
    }

    /// Scrolls until a position in the text is visible. Does nothing while the
    /// editor is off screen.
    public func scroll(to position: String.Index) { scroll(to: position..<position) }

    /// Scrolls until part of the text is visible. Does nothing while the
    /// editor is off screen.
    ///
    /// If it doesn't all fit, this shows the start.
    public func scroll(to range: Range<String.Index>) {
        guard let corePath else { return }
        Effect.untracked { sync() }
        let range = currentText.scalarOffsets(of: range)
        if !range.isEmpty { tk.run(corePath, "see", tkIndex(range.upperBound)) }
        tk.run(corePath, "see", tkIndex(range.lowerBound))
    }

    // MARK: Styles

    /// Changes the look of part of the text, until you call ``clearStyles()``
    /// or replace the text.
    ///
    /// `range` is a range of ``text``. The style moves along when the user
    /// edits the text around it.
    public func apply(_ style: TextStyle, to range: Range<String.Index>) {
        addMark(range) { $0.style = style }
    }

    /// Removes all styles. Links stay.
    public func clearStyles() { removeMarks { !$0.isLink } }

    // MARK: Links

    /// Makes part of the text clickable, until you call ``clearLinks()`` or
    /// replace the text.
    ///
    /// ```swift
    /// if let range = editor.text.range(of: "the manual") {
    ///     editor.addLink(range) { showManual() }
    /// }
    /// ```
    ///
    /// Links also work when ``isEditable`` is off.
    public func addLink(
        _ range: Range<String.Index>, style: TextStyle = .link, action: @escaping @MainActor () -> Void
    ) {
        addMark(range) { mark in
            mark.isLink = true
            mark.style = style
            mark.cursor = .pointingHand
            mark.handlers = [(["<Button-1>"], { _ in action(); return false })]
        }
    }

    /// Chooses what happens when the user clicks a link that came with an
    /// `AttributedString`.
    ///
    /// By default, web and email links open in their usual apps, and other
    /// links do nothing.
    @discardableResult
    public func onOpenLink(_ action: @escaping @MainActor (URL) -> Void) -> Self {
        linkAction = action
        return self
    }

    /// Runs an action when something happens in part of the text, until you
    /// call ``clearLinks()`` or replace the text.
    ///
    /// ```swift
    /// editor.on(.enter, in: range) { _ in status = "A spelling mistake" }
    /// ```
    ///
    /// - Parameters:
    ///   - event: A mouse or key event. Text can't respond to the others,
    ///     including scrolling.
    ///   - range: The part of ``text`` to watch.
    ///   - cursor: The pointer to show over it, or `nil` for the usual one.
    ///   - action: What to do, given the details of the event. Mouse positions
    ///     are from the top left corner of the editor.
    @discardableResult
    public func on<Payload>(
        _ event: EventKind<Payload>, in range: Range<String.Index>, cursor: Cursor? = nil,
        perform action: @escaping @MainActor (Payload) -> Void
    ) -> Self {
        addMark(range) { mark in
            mark.isLink = true
            mark.cursor = cursor
            mark.handlers = [(event.sequences(), event.handler(preventDefault: false, action) { nil })]
        }
        return self
    }

    /// Removes all links, and all actions added with
    /// ``on(_:in:cursor:perform:)``.
    public func clearLinks() {
        guard marks.contains(where: \.isLink) else { return }
        removeMarks { $0.isLink }
        linkCallbacks.removeAll()
        showUsualCursor()
    }

    // MARK: Styles and links in Tk

    private func addMark(_ range: Range<String.Index>, configure: (inout TextMark) -> Void) {
        Effect.untracked {
            sync()
            keepOffScreenText()
            var mark = TextMark(name: nextName("mark"), ranges: [currentText.scalarOffsets(of: range)])
            configure(&mark)
            marks.append(mark)
            showMark(mark)
        }
    }

    private func removeMarks(where isIncluded: (TextMark) -> Bool) {
        let names = marks.filter(isIncluded).map(\.name)
        marks.removeAll(where: isIncluded)
        if let corePath, !names.isEmpty { tk.run(words: [corePath, "tag", "delete"] + names) }
    }

    private func showMark(_ mark: TextMark, callbacks: CallbackBag? = nil) {
        guard let corePath else { return }
        let callbacks = callbacks ?? linkCallbacks
        tk.run(words: [corePath, "tag", "configure", mark.name] + (mark.style?.options ?? []))
        for range in mark.ranges where !range.isEmpty {
            tk.run(corePath, "tag", "add", mark.name, tkIndex(range.lowerBound), tkIndex(range.upperBound))
        }
        for (sequences, handler) in mark.handlers {
            bind(mark, sequences, in: callbacks) { [weak self] event in
                guard let self, self.shouldBeEnabled else { return false }
                return handler(event)
            }
        }
        if let cursor = mark.cursor {
            bind(mark, ["<Enter>"], in: callbacks) { [weak self] _ in
                if let self, self.shouldBeEnabled, let corePath = self.corePath {
                    self.tk.run(corePath, "configure", "-cursor", cursor.tkName)
                }
                return false
            }
            bind(mark, ["<Leave>"], in: callbacks) { [weak self] _ in self?.showUsualCursor(); return false }
        }
        tk.run(corePath, "tag", "raise", "sel")
    }

    override func themeDidChange() {
        super.themeDidChange()
        guard let corePath else { return }
        for mark in marks {
            if let style = mark.style { tk.run(words: [corePath, "tag", "configure", mark.name] + style.options) }
        }
        showAttributes(again: true)
    }

    // MARK: Attributes in Tk

    /// Shows the attributes of the bound text, if it has any.
    ///
    /// The attributed string is always right. Tk's tags only follow it, and
    /// are made anew after each change.
    private func showAttributes(again: Bool = false) {
        guard let corePath, let styledValue else { return }
        Effect.untracked {
            let text = styledValue.wrappedValue
            // If the texts differ, `show(_:)` comes first and then calls this.
            guard again || text != shownStyledText, text.plainText == shownText else { return }
            removeAttributes()
            shownStyledText = text

            var marks: [StyledRun.Look: TextMark] = [:]
            for run in text.styledRuns(font: font) where run.look != .plain {
                marks[run.look, default: attributeMark(for: run.look)].ranges.append(run.range)
            }
            for mark in marks.values {
                showMark(mark, callbacks: attributeCallbacks)
                // Styles from `apply(_:to:)` go on top.
                tk.run(corePath, "tag", "lower", mark.name)
                attributeTags.append(mark.name)
            }
        }
    }

    private func attributeMark(for look: StyledRun.Look) -> TextMark {
        var mark = TextMark(name: nextName("look"), ranges: [], style: look.style)
        if let link = look.link {
            mark.isLink = true
            mark.cursor = .pointingHand
            mark.handlers = [(["<Button-1>"], { [weak self] _ in self?.linkAction(link); return false })]
        }
        return mark
    }

    private func removeAttributes() {
        guard let corePath, !attributeTags.isEmpty else { return }
        tk.run(words: [corePath, "tag", "delete"] + attributeTags)
        attributeTags = []
        attributeCallbacks.removeAll()
        showUsualCursor()
    }

    private func bind(
        _ mark: TextMark, _ sequences: [String], in callbacks: CallbackBag, _ handler: @escaping RawEventHandler
    ) {
        guard let corePath else { return }
        let script = RawEvent.script(for: handler, in: callbacks)
        for sequence in sequences { tk.run(corePath, "tag", "bind", mark.name, sequence, "+" + script) }
    }

    private func showUsualCursor() {
        if let corePath { tk.run(corePath, "configure", "-cursor", cursor?.tkName ?? "xterm") }
    }

    private func nextName(_ kind: String) -> String {
        lastID += 1
        return "swifttk_\(kind)\(lastID)"
    }

    // MARK: Widgets and images in the text

    /// Puts a widget in the text, at a position or at the cursor.
    ///
    /// ```swift
    /// editor.embed(Button("Run") { run(example) }, at: editor.text.endIndex)
    /// ```
    ///
    /// The widget moves along with the text around it, but isn't part of
    /// ``text``. It goes away if you remove it with ``remove(_:)-(Widget)``,
    /// if the user deletes it, or if you replace the text.
    ///
    /// - Note: Adding or removing widgets and images clears the undo history.
    public func embed(_ widget: Widget, at position: String.Index? = nil) {
        // The stack takes care of the widget's padding and visibility.
        embed(.widget(HStack { widget }), at: position)
    }

    /// Puts a component in the text, at a position or at the cursor.
    ///
    /// This works like ``embed(_:at:)-(Widget,_)``.
    public func embed(_ component: some Component, at position: String.Index? = nil) {
        embed(component.body, at: position)
    }

    /// Puts an image in the text, at a position or at the cursor.
    ///
    /// This works like ``embed(_:at:)-(Widget,_)``.
    public func embed(_ image: Image, at position: String.Index? = nil) {
        embed(.image(image), at: position)
    }

    /// Removes a widget from the text.
    public func remove(_ widget: Widget) {
        removeEmbeds { embed in
            if case .widget(let stack) = embed.content { stack.children.contains { $0 === widget } } else { false }
        }
    }

    /// Removes an image from the text, everywhere it appears.
    public func remove(_ image: Image) {
        removeEmbeds { embed in
            if case .image(let shown) = embed.content { shown === image } else { false }
        }
    }

    private func embed(_ content: TextEmbed.Content, at position: String.Index?) {
        Effect.untracked {
            sync()
            keepOffScreenText()
            let offset: Int
            if let position {
                offset = currentText.scalarOffset(of: position)
            } else if let corePath {
                offset = self.offset(ofTkIndex: "insert", in: corePath)
            } else {
                offset = savedInsertion ?? text.unicodeScalars.count
            }
            let embed = TextEmbed(name: nextName("embed"), content: content, offset: offset)
            if case .widget(let stack) = content { stack.parent = self }
            // Keep the order, with the newest last among those at the same place.
            let index = embeds.firstIndex { $0.offset > offset } ?? embeds.endIndex
            let tkPosition = position == nil ? "insert" : tkIndex(offset, afterEmbeds: true)
            embeds.insert(embed, at: index)
            showEmbed(embed, at: tkPosition)
            afterEmbedsChange()
        }
    }

    private func showEmbed(_ embed: TextEmbed, at tkPosition: String) {
        guard let corePath else { return }
        withEditing {
            switch embed.content {
            case .image(let image):
                tk.run(corePath, "image", "create", tkPosition, "-image", image, "-name", embed.name)
            case .widget(let stack):
                stack.realize(under: corePath)
                guard let path = stack.path else { return }
                embed.name = path
                tk.run(corePath, "window", "create", tkPosition, "-window", path)
                // Tk destroys the widget when the user deletes it.
                let script = RawEvent.script(
                    for: { [weak self, weak stack] event in
                        if let self, let stack, event.window == path, stack.parent === self { stack.detach() }
                        return false
                    }, in: callbacks)
                tk.run("bind", path, "<Destroy>", script)
            }
        }
    }

    private func removeEmbeds(where isIncluded: (TextEmbed) -> Bool) {
        let removed = embeds.filter(isIncluded)
        guard !removed.isEmpty else { return }
        Effect.untracked {
            if let corePath {
                sync()
                withEditing {
                    for embed in removed where embeds.contains(where: { $0 === embed }) {
                        tk.run(corePath, "delete", embed.name)
                    }
                }
            }
            embeds.removeAll { embed in removed.contains { $0 === embed } }
            for embed in removed { embed.release() }
            afterEmbedsChange()
        }
    }

    /// Forgets what the user deleted.
    private func dropDeletedEmbeds() {
        guard let corePath, !embeds.isEmpty else { return }
        let names = Set(embedsInTk(corePath).map(\.name))
        let deleted = embeds.filter { !names.contains($0.name) }
        guard !deleted.isEmpty else { return }
        embeds.removeAll { !names.contains($0.name) }
        for embed in deleted { embed.release() }
        afterEmbedsChange()
    }

    private func afterEmbedsChange() {
        guard let corePath else { return }
        // Tk remembers edits by position. Those are wrong once something appears or
        // disappears without being recorded, and undoing would scramble the text.
        tk.run(corePath, "edit", "reset")
        checkSelection()
    }

    /// The embedded widgets and images in Tk, in order.
    private func embedsInTk(_ corePath: String) -> [(name: String, index: String)] {
        let words = tk.run(corePath, "dump", "-image", "-window", "1.0", "end").list
        return stride(from: 0, to: words.count - 2, by: 3).map { (words[$0 + 1], words[$0 + 2]) }
    }

    // MARK: Positions

    // Positions are counted in Unicode scalars from the start of the text. Tk 9 counts
    // the same way. Tk 8.6 measures distances in UTF-16 units, but newer releases of it
    // move by whole characters. Tk's own positions also count embedded objects, which
    // aren't in our text.

    private static let emojiHandling: (countsUTF16: Bool, movesByUTF16: Bool) = {
        let tk = Runtime.shared.interpreter
        let probe = ".swifttk_probe"
        tk.run("text", probe)
        tk.run(probe, "insert", "1.0", "🎉")
        let length = tk.run(probe, "count", "-chars", "1.0", "end-1c").int
        let isOneStep = tk.run(probe, "compare", "1.0 + 1 indices", "==", "end-1c").bool
        tk.run("destroy", probe)
        return (length == 2, !isOneStep)
    }()

    /// Returns how far Tk has to move from the start to reach a position.
    private func tkSteps(to offset: Int) -> Int {
        let text = currentText
        return Self.emojiHandling.movesByUTF16 ? text[..<text.index(atScalar: offset)].utf16.count : offset
    }

    /// Converts a distance that Tk measured from the start to a position.
    private func offset(ofTkCount count: Int) -> Int {
        let text = currentText
        if !Self.emojiHandling.countsUTF16 { return min(count, text.unicodeScalars.count) }
        let index = text.utf16.index(text.startIndex, offsetBy: count, limitedBy: text.endIndex)
        return text.scalarOffset(of: index ?? text.endIndex)
    }

    /// Returns Tk's index for a position.
    ///
    /// - Parameter afterEmbeds: Whether to go after any embedded objects at
    ///   the position, rather than before.
    private func tkIndex(_ offset: Int, afterEmbeds: Bool = false) -> String {
        guard let corePath else { return "1.0" }
        let count = tkSteps(to: offset)
        if embeds.isEmpty { return "1.0 + \(count) indices" }
        // `any chars` skips embedded objects, including those at the destination. To
        // end up before those, go to the character before and take one step.
        var index = "1.0"
        if count > 0 {
            index = tk.run(corePath, "index", "1.0 + \(count - 1) any chars").string
            while isEmbed(at: index, in: corePath) { index = next(index, in: corePath) }
            index = next(index, in: corePath)
        }
        if afterEmbeds {
            while isEmbed(at: index, in: corePath) { index = next(index, in: corePath) }
        }
        return index
    }

    private func next(_ index: String, in corePath: String) -> String {
        tk.run(corePath, "index", "\(index) + 1 indices").string
    }

    private func isEmbed(at index: String, in corePath: String) -> Bool {
        tk.run(corePath, "get", index).string.isEmpty && tk.run(corePath, "compare", index, "<", "end").bool
    }

    /// Returns the position of one of Tk's indices.
    private func offset(ofTkIndex index: String, in corePath: String) -> Int {
        offset(ofTkCount: tk.run(corePath, "count", "-chars", "1.0", index).int)
    }

    // MARK: Keeping Tk and Swift in step

    /// The text that positions refer to.
    private var currentText: String { corePath == nil ? text : shownText ?? "" }

    /// Brings Tk and the binding together now, rather than after the current
    /// event.
    private func sync() {
        guard corePath != nil else { return }
        let text = text
        if text != shownText { show(text) } else { pullTextFromTk() }
        dropDeletedEmbeds()
    }

    /// Replaces Tk's text with the text from the binding.
    private func show(_ text: String) {
        guard let corePath, text != shownText else { return }
        Effect.untracked {
            let removed = embeds
            embeds = []
            clearStyles()
            clearLinks()
            withEditing {
                tk.run(corePath, "delete", "1.0", "end")
                tk.run(corePath, "insert", "1.0", text)
                tk.run(corePath, "mark", "set", "insert", "1.0")
            }
            for embed in removed { embed.release() }
            tk.run(corePath, "edit", "reset")
            tk.run(corePath, "edit", "modified", false)
            shownText = text
            showAttributes(again: true)
            checkSelection()
        }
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
        showAttributes()
        // The same place in Tk may be another position in the new text.
        selectionObservers.notify()
    }

    /// Runs `body` with editing allowed. Tk also blocks our own changes to a
    /// read-only widget.
    private func withEditing(_ body: () -> Void) {
        guard let corePath else { return }
        tk.run(corePath, "configure", "-state", "normal")
        body()
        showEditable()
    }

    /// Handles anything the user may have done to the text or selection.
    private func userDidSomething() {
        guard corePath != nil else { return }
        Effect.untracked { sync() }
        checkSelection()
    }

    // MARK: Life cycle

    /// Notes which text the marks and embeds belong to while off screen, and
    /// drops them if it's no longer the same.
    private func keepOffScreenText() {
        guard corePath == nil else { return }
        let text = text
        if let offScreenText, offScreenText != text { removeEverything() }
        offScreenText = text
    }

    private func removeEverything() {
        for embed in embeds { embed.release() }
        embeds = []
        marks = []
    }

    override func didRealize() {
        super.didRealize()
        guard let corePath else { return }
        tk.letWindowHandleKeysFirst(corePath)
        let text = Effect.untracked { value.wrappedValue }
        if offScreenText != nil, offScreenText != text { removeEverything() }
        offScreenText = nil
        let (marks, embeds) = (marks, embeds)
        self.marks = []
        self.embeds = []
        shownText = nil
        // Nothing has moved yet, so don't report the cursor.
        let handlers = selectionHandlers
        selectionHandlers = []
        show(text)
        for embed in embeds {
            let position = tkIndex(min(embed.offset, text.unicodeScalars.count), afterEmbeds: true)
            self.embeds.append(embed)
            showEmbed(embed, at: position)
        }
        self.marks = marks
        for mark in marks { showMark(mark) }
        if let savedSelection {
            select(text.range(atScalars: savedSelection))
        } else if let savedInsertion {
            let position = text.index(atScalar: savedInsertion)
            select(position..<position)
        }
        savedSelection = nil
        savedInsertion = nil
        tk.run(corePath, "edit", "reset")
        lastSelection = rawSelection
        selectionHandlers = handlers

        let script = RawEvent.script(for: { [weak self] _ in self?.userDidSomething(); return false }, in: callbacks)
        tk.run("bind", corePath, "<<Modified>>", script)
        // Tk doesn't say when the cursor moves, so look after everything that can move
        // it. One extra tag comes last, when Tk has handled the event. The other comes
        // just before Tk's own handling.
        var tags = tk.run("bindtags", corePath).list
        tags.insert(deletionTag, at: tags.firstIndex(of: "Text") ?? tags.endIndex)
        tk.run("bindtags", corePath, tags + [observerTag])
        for sequence in observedSequences { tk.run("bind", observerTag, sequence, script) }
        for (sequence, isForward) in deletionKeys {
            let script = RawEvent.script(
                for: { [weak self] _ in self?.deleteNextToEmbeds(forward: isForward) ?? false }, in: callbacks)
            tk.run("bind", deletionTag, sequence, script)
        }
    }

    private var deletionTag: String { "swifttk_deletion(\(corePath ?? ""))" }
    private let deletionKeys = [("<BackSpace>", false), ("<Delete>", true)]

    /// Deletes one character or embedded object at the cursor.
    ///
    /// Tk 9 deletes both when they're next to each other.
    private func deleteNextToEmbeds(forward: Bool) -> Bool {
        guard let corePath, !embeds.isEmpty, isEditable, shouldBeEnabled, !hasSelection else { return false }
        Effect.untracked { sync() }
        let text = currentText
        let cursor = text.index(atScalar: offset(ofTkIndex: "insert", in: corePath))
        let isAtStart = tk.run(corePath, "compare", "insert", "==", "1.0").bool
        if forward, isEmbed(at: "insert", in: corePath) {
            tk.run(corePath, "delete", "insert")
        } else if !forward, !isAtStart, isEmbed(at: "insert - 1 indices", in: corePath) {
            tk.run(corePath, "delete", "insert - 1 indices")
        } else if forward, cursor < text.endIndex {
            let end = text.scalarOffset(of: text.index(after: cursor))
            tk.run(corePath, "delete", "insert", tkIndex(end))
        } else if !forward, cursor > text.startIndex {
            let start = text.scalarOffset(of: text.index(before: cursor))
            tk.run(corePath, "delete", tkIndex(start, afterEmbeds: true), "insert")
        }
        tk.run(corePath, "see", "insert")
        userDidSomething()
        return true
    }

    private var observerTag: String { "swifttk_observer(\(corePath ?? ""))" }
    private let observedSequences = ["<KeyPress>", "<KeyRelease>", "<ButtonPress>", "<ButtonRelease>", "<<Selection>>"]

    override func tearDown() {
        if let corePath {
            // When this editor is inside another that just lost it, Tk's half is gone.
            if tk.run("winfo", "exists", corePath).bool { saveStateFromTk(corePath) }
            for sequence in observedSequences { tk.run("bind", observerTag, sequence, "") }
            for (sequence, _) in deletionKeys { tk.run("bind", deletionTag, sequence, "") }
        }
        for embed in embeds { embed.stack?.tearDown() }
        linkCallbacks.removeAll()
        attributeCallbacks.removeAll()
        attributeTags = []
        shownStyledText = nil
        super.tearDown()
    }

    /// Saves what only Tk knows, for when the editor appears again.
    private func saveStateFromTk(_ corePath: String) {
        Effect.untracked {
            pullTextFromTk()
            dropDeletedEmbeds()
            savedInsertion = offset(ofTkIndex: "insert", in: corePath)
            savedSelection = selectedOffsets
            for index in marks.indices {
                let bounds = tk.run(corePath, "tag", "ranges", marks[index].name).list
                    .map { offset(ofTkIndex: $0, in: corePath) }
                marks[index].ranges = stride(from: 0, to: bounds.count - 1, by: 2).map { bounds[$0]..<bounds[$0 + 1] }
            }
            let order = embedsInTk(corePath)
            embeds = order.compactMap { item in
                let embed = embeds.first { $0.name == item.name }
                embed?.offset = offset(ofTkIndex: item.index, in: corePath)
                return embed
            }
            offScreenText = shownText
        }
    }

    override func setEffectsPaused(_ isPaused: Bool) {
        super.setEffectsPaused(isPaused)
        for embed in embeds { embed.stack?.setEffectsPaused(isPaused) }
    }

    override func updateEnabled() {
        showEditable()
        for embed in embeds { embed.stack?.updateEnabled() }
    }

    private func showEditable() {
        guard let corePath else { return }
        tk.run(corePath, "configure", "-state", isEditable && shouldBeEnabled ? "normal" : "disabled")
    }
}

/// Lets a binding that's made before its editor find the cursor later.
@MainActor
private final class CursorSource { weak var editor: TextEditor? }

/// A style or link for part of the text. Each is a tag in Tk.
private struct TextMark {
    let name: String
    /// The parts of the text it covers, in Unicode scalars. Tk keeps track of
    /// these while the editor is on screen.
    var ranges: [Range<Int>]
    var style: TextStyle?
    var isLink = false
    var cursor: Cursor?
    var handlers: [(sequences: [String], handler: RawEventHandler)] = []
}

/// A widget or image in the text.
@MainActor
private final class TextEmbed {
    enum Content {
        case image(Image)
        case widget(HStack)
    }

    /// What Tk calls it. For a widget, this is its path.
    var name: String
    let content: Content
    /// The position when it was added, or when the editor was last on screen.
    var offset: Int

    init(name: String, content: Content, offset: Int) {
        self.name = name
        self.content = content
        self.offset = offset
    }

    var stack: HStack? { if case .widget(let stack) = content { stack } else { nil } }

    /// Takes the widget off screen, if it still is there.
    func release() { if let stack, stack.parent != nil { stack.detach() } }
}

extension String {
    /// Returns a position in Unicode scalars, limited to the length of the
    /// text.
    fileprivate func scalarOffset(of index: String.Index) -> Int {
        var index = Swift.min(Swift.max(index, startIndex), endIndex)
        // A position from another text can be in the middle of a character.
        while index > startIndex, index.samePosition(in: unicodeScalars) == nil { index = utf8.index(before: index) }
        return unicodeScalars.distance(from: startIndex, to: index)
    }

    fileprivate func scalarOffsets(of range: Range<String.Index>) -> Range<Int> {
        scalarOffset(of: range.lowerBound)..<scalarOffset(of: range.upperBound)
    }

    fileprivate func index(atScalar offset: Int) -> String.Index {
        unicodeScalars.index(startIndex, offsetBy: Swift.max(0, offset), limitedBy: endIndex) ?? endIndex
    }

    fileprivate func range(atScalars range: Range<Int>) -> Range<String.Index> {
        index(atScalar: range.lowerBound)..<index(atScalar: range.upperBound)
    }
}
