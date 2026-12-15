import Foundation

extension AttributeScopes {
    /// The attributes that ``TextEditor``, ``Label``, and ``Table`` show.
    ///
    /// ```swift
    /// var text = AttributedString("Saved to iCloud")
    /// text.foregroundColor = .green
    /// if let range = text.range(of: "iCloud") { text[range].isBold = true }
    /// ```
    ///
    /// Foundation's `link` works too, and so does inline Markdown on macOS.
    public struct SwiftTkAttributes: AttributeScope {
        /// The text color.
        public let foregroundColor: ForegroundColorAttribute
        /// The color behind the text.
        public let backgroundColor: BackgroundColorAttribute
        /// The font.
        public let font: FontAttribute
        /// Whether the text is bold, in whatever font it has.
        public let isBold: BoldAttribute
        /// Whether the text is italic, in whatever font it has.
        public let isItalic: ItalicAttribute
        /// Whether the text is underlined.
        public let isUnderlined: UnderlineAttribute
        /// Whether the text has a line through it.
        public let isStruckThrough: StrikethroughAttribute
        /// Anything else a ``TextStyle`` can do, such as alignment and
        /// indents. The other attributes win over it.
        public let textStyle: TextStyleAttribute
        /// Foundation's own attributes.
        public let foundation: FoundationAttributes
    }

    /// The attributes that SwiftTk shows.
    public var swiftTk: SwiftTkAttributes.Type { SwiftTkAttributes.self }
}

extension AttributeScopes.SwiftTkAttributes {
    /// The key of ``foregroundColor``.
    public enum ForegroundColorAttribute: AttributedStringKey {
        public typealias Value = Color
        public static let name = "SwiftTk.ForegroundColor"
    }

    /// The key of ``backgroundColor``.
    public enum BackgroundColorAttribute: AttributedStringKey {
        public typealias Value = Color
        public static let name = "SwiftTk.BackgroundColor"
    }

    /// The key of ``font``.
    public enum FontAttribute: AttributedStringKey {
        public typealias Value = Font
        public static let name = "SwiftTk.Font"
    }

    /// The key of ``isBold``.
    public enum BoldAttribute: AttributedStringKey {
        public typealias Value = Bool
        public static let name = "SwiftTk.Bold"
    }

    /// The key of ``isItalic``.
    public enum ItalicAttribute: AttributedStringKey {
        public typealias Value = Bool
        public static let name = "SwiftTk.Italic"
    }

    /// The key of ``isUnderlined``.
    public enum UnderlineAttribute: AttributedStringKey {
        public typealias Value = Bool
        public static let name = "SwiftTk.Underline"
    }

    /// The key of ``isStruckThrough``.
    public enum StrikethroughAttribute: AttributedStringKey {
        public typealias Value = Bool
        public static let name = "SwiftTk.Strikethrough"
    }

    /// The key of ``textStyle``.
    public enum TextStyleAttribute: AttributedStringKey {
        public typealias Value = TextStyle
        public static let name = "SwiftTk.TextStyle"
    }
}

extension AttributeDynamicLookup {
    /// Finds SwiftTk's attributes by name, so you can write
    /// `text.foregroundColor`.
    public subscript<Key: AttributedStringKey>(
        dynamicMember keyPath: KeyPath<AttributeScopes.SwiftTkAttributes, Key>
    ) -> Key { self[Key.self] }
}

// MARK: - Showing attributes

/// Part of an attributed string, as Tk shows it.
struct StyledRun {
    /// How a run looks and what it links to. Runs with equal looks share a
    /// Tk tag.
    struct Look: Hashable {
        var style: TextStyle
        var link: URL?

        static let plain = Look(style: TextStyle())
    }

    /// The position in Unicode scalars.
    var range: Range<Int>
    var text: String
    var look: Look
}

extension AttributedString {
    /// The text without its attributes.
    var plainText: String { String(characters) }

    /// Returns the parts with the same attributes, in order.
    ///
    /// - Parameter font: The font of text that doesn't have one, as a base
    ///   for bold and italics.
    func styledRuns(font: Font) -> [StyledRun] {
        var offset = 0
        return runs.map { run in
            let text = String(String.UnicodeScalarView(unicodeScalars[run.range]))
            let start = offset
            offset += text.unicodeScalars.count
            return StyledRun(range: start..<offset, text: text, look: run.attributes.look(font: font))
        }
    }

    /// Replaces the text. What stays the same keeps its attributes, and new
    /// text gets those of the text around it.
    ///
    /// - Parameter cursor: Where the cursor is after the change, in Unicode
    ///   scalars. It settles which of two equal letters is the new one.
    mutating func updateText(to newText: String, cursor: Int?) {
        let old = Array(unicodeScalars), new = Array(newText.unicodeScalars)
        guard old != new else { return }
        let shared = Swift.min(old.count, new.count)
        func matchesAtEnd(_ count: Int) -> Bool { old[old.count - count - 1] == new[new.count - count - 1] }

        var suffix = 0
        let afterCursor = Swift.min(shared, new.count - Swift.min(cursor ?? 0, new.count))
        while suffix < afterCursor, matchesAtEnd(suffix) { suffix += 1 }
        var prefix = 0
        while prefix < shared - suffix, old[prefix] == new[prefix] { prefix += 1 }
        while suffix < shared - prefix, matchesAtEnd(suffix) { suffix += 1 }

        let start = unicodeScalars.index(startIndex, offsetBy: prefix)
        let end = unicodeScalars.index(start, offsetBy: old.count - suffix - prefix)
        let inserted = String(String.UnicodeScalarView(new[prefix..<(new.count - suffix)]))
        let attributes = attributesForInsertion(replacing: start..<end)
        replaceSubrange(start..<end, with: AttributedString(inserted, attributes: attributes))
    }

    private func attributesForInsertion(replacing range: Range<AttributedString.Index>) -> AttributeContainer {
        func attributes(at index: AttributedString.Index) -> AttributeContainer { runs[index].attributes }
        if !range.isEmpty { return attributes(at: range.lowerBound) }
        guard !unicodeScalars.isEmpty else { return AttributeContainer() }
        guard range.lowerBound > startIndex else {
            var first = attributes(at: startIndex)
            first.link = nil
            return first
        }
        var before = attributes(at: unicodeScalars.index(before: range.lowerBound))
        // Typing after a link doesn't make it longer.
        if range.lowerBound == endIndex || attributes(at: range.lowerBound).link != before.link { before.link = nil }
        return before
    }

    /// Returns the range between two positions in Unicode scalars.
    func range(atScalars range: Range<Int>) -> Range<AttributedString.Index> {
        let start = unicodeScalars.index(startIndex, offsetBy: range.lowerBound)
        return start..<unicodeScalars.index(start, offsetBy: range.count)
    }
}

extension AttributeContainer {
    fileprivate func look(font baseFont: Font) -> StyledRun.Look {
        let link = self.link
        var style = self.textStyle ?? TextStyle()
        if link != nil {
            style.color = style.color ?? TextStyle.link.color
            style.isUnderlined = true
        }
        if let color = self.foregroundColor { style.color = color }
        if let color = self.backgroundColor { style.background = color }

        var font = self.font ?? style.font
        var isBold = self.isBold, isItalic = self.isItalic, isStruckThrough = self.isStruckThrough
        #if canImport(Darwin)
        // This is how Markdown arrives. Foundation doesn't have it on Linux.
        if let intent = self.inlinePresentationIntent {
            if intent.contains(.stronglyEmphasized) { isBold = isBold ?? true }
            if intent.contains(.emphasized) { isItalic = isItalic ?? true }
            if intent.contains(.strikethrough) { isStruckThrough = isStruckThrough ?? true }
            if intent.contains(.code) { font = font ?? baseFont.monospacedVariant }
        }
        #endif
        if let isUnderlined = self.isUnderlined { style.isUnderlined = isUnderlined }
        if let isStruckThrough { style.isStruckThrough = isStruckThrough }
        if let isBold { font = (font ?? baseFont).bold(isBold) }
        if let isItalic { font = (font ?? baseFont).italic(isItalic) }
        style.font = font
        return StyledRun.Look(style: style, link: link)
    }
}
