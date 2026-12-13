import Foundation

/// A font, with a size and style.
///
/// Start with a standard font and adjust it:
///
/// ```swift
/// Label("Warning", font: .body.bold())
/// TextEditor($code).set(\.font, to: .monospaced.size(14))
/// ```
public struct Font: Hashable, Sendable {
    enum Family: Hashable, Sendable {
        case standard(Standard)
        case custom(String)
    }

    enum Standard: String, Sendable {
        case body = "TkDefaultFont"
        case text = "TkTextFont"
        case monospaced = "TkFixedFont"
        case heading = "TkHeadingFont"
        case caption = "TkSmallCaptionFont"
    }

    private let family: Family
    private var points: Int?
    private var isBold = false
    private var isItalic = false
    private var isUnderlined = false
    private var isStruckThrough = false

    private init(_ family: Family, points: Int? = nil, isBold: Bool = false) {
        self.family = family
        self.points = points
        self.isBold = isBold
    }

    /// For labels and most controls.
    public static let body = Font(.standard(.body))
    /// For text the user edits.
    public static let text = Font(.standard(.text))
    /// A fixed-width font, for code.
    public static let monospaced = Font(.standard(.monospaced))
    /// For column titles in tables.
    public static let heading = Font(.standard(.heading))
    /// Small, for less important text.
    public static let caption = Font(.standard(.caption))
    /// Large and bold, for section titles.
    public static let title = Font(.standard(.body), points: 18, isBold: true)
    /// Very large and bold.
    public static let largeTitle = Font(.standard(.body), points: 28, isBold: true)

    /// The standard font at a given size, in points.
    public static func system(size: Int) -> Font { Font(.standard(.body), points: size) }

    /// An installed font, by name. Tk picks a similar one if it isn't
    /// installed.
    ///
    /// See ``installedFamilies`` for the names you can use.
    public static func custom(_ name: String, size: Int) -> Font { Font(.custom(name), points: size) }

    /// The names of all installed fonts.
    @MainActor
    public static var installedFamilies: [String] {
        Runtime.shared.interpreter.run("font", "families").list.sorted()
    }

    /// The same font at another size, in points.
    public func size(_ points: Int) -> Font { with(\.points, points) }
    /// The same font in bold. Pass `false` to turn bold off.
    public func bold(_ isOn: Bool = true) -> Font { with(\.isBold, isOn) }
    /// The same font in italics. Pass `false` to turn italics off.
    public func italic(_ isOn: Bool = true) -> Font { with(\.isItalic, isOn) }
    /// The same font, underlined. Pass `false` to turn the line off.
    public func underlined(_ isOn: Bool = true) -> Font { with(\.isUnderlined, isOn) }
    /// The same font, struck through. Pass `false` to turn the line off.
    public func struckThrough(_ isOn: Bool = true) -> Font { with(\.isStruckThrough, isOn) }

    private func with<T>(_ keyPath: WritableKeyPath<Font, T>, _ value: T) -> Font {
        var copy = self
        copy[keyPath: keyPath] = value
        return copy
    }
}

extension Font: TclRepresentable {
    var tclValue: TclValue {
        let interpreter = Runtime.shared.interpreter
        let styles = [
            (isBold, "bold"), (isItalic, "italic"),
            (isUnderlined, "underline"), (isStruckThrough, "overstrike"),
        ].filter(\.0).map(\.1)

        let name: String
        let standardSize: Int
        switch family {
        case .standard(let standard):
            // An unmodified standard font keeps following the system setting.
            if points == nil, styles.isEmpty { return .string(standard.rawValue) }
            name = interpreter.run("font", "actual", standard.rawValue, "-family").string
            standardSize = interpreter.run("font", "actual", standard.rawValue, "-size").int
        case .custom(let custom):
            name = custom
            standardSize = 12
        }
        return .list([.string(name), .int(points ?? standardSize)] + styles.map { .string($0) })
    }
}
