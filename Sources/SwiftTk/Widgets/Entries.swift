import Foundation

/// The features shared by ``TextField``, ``Stepper``, and ``ComboBox``.
@MainActor
public class EntryControl: Widget {
    /// The width, in average characters.
    public var columns: Int {
        get { option("-width", default: 20) }
        set { setOption("-width", newValue) }
    }

    /// The font of the text.
    public var font: Font {
        get { option("-font", default: .text) }
        set { setOption("-font", newValue) }
    }

    /// How to align the text.
    public var textAlignment: HorizontalAlignment {
        get { .init(tkSide: option("-justify", default: "left")) }
        set { setOption("-justify", newValue.tkSide) }
    }

    /// Whether the text is a value the control accepts, such as a number
    /// within a ``Stepper``'s range.
    public private(set) var isValid = true

    /// Selects all the text.
    public func selectAll() {
        guard let corePath else { return }
        tk.run(corePath, "selection", "range", 0, "end")
        tk.run(corePath, "icursor", "end")
    }

    /// Runs an action when the user presses Return.
    @discardableResult
    public func onSubmit(_ action: @escaping @MainActor () -> Void) -> Self {
        addEventHandler(["<Return>"]) { _ in action(); return false }
        return self
    }

    /// Connects the control's text to a value.
    ///
    /// Invalid text turns red and leaves the value alone. When the control
    /// loses focus, the last valid text comes back.
    func linkText<Value: Equatable>(
        to value: Binding<Value>,
        parse: @escaping @MainActor (String) -> Value?,
        format: @escaping @MainActor (Value) -> String
    ) {
        var typedValue: Value?
        linkValue(
            "-textvariable",
            read: { format(value.wrappedValue) },
            isCurrent: { text in
                if let parsed = parse(text) { return parsed == value.wrappedValue }
                // Typing over a selection first deletes it, which can change the value.
                // Keep the start of the new text, such as "-", even if it isn't valid yet.
                return typedValue.map { $0 == value.wrappedValue } ?? false
            },
            write: { [weak self] text in
                let parsed = parse(text)
                self?.setValid(parsed != nil)
                if let parsed {
                    value.wrappedValue = parsed
                    typedValue = parsed
                }
            }
        )
        addEventHandler(["<FocusOut>"]) { [weak self] _ in
            self?.resetLinkedValue()
            self?.setValid(true)
            return false
        }
    }

    private func setValid(_ isValid: Bool) {
        guard isValid != self.isValid else { return }
        self.isValid = isValid
        setOption("-foreground", isValid ? "" : Color.red.tclValue)
    }

    override func didRealize() {
        super.didRealize()
        corePath.map(tk.letWindowHandleKeysFirst)
    }
}

/// A single line of text to edit.
///
/// ```swift
/// @State var name = ""
/// @State var age = 30
///
/// TextField($name).onSubmit { save() }
/// TextField(value: $age)
/// ```
///
/// Use a ``TextEditor`` for longer text.
@MainActor
public final class TextField: EntryControl {
    override class var command: String { "ttk::entry" }

    /// Creates a field for a string. Set `isSecure` to hide the text, as for
    /// a password.
    public init(_ text: Binding<String>, isSecure: Bool = false) {
        super.init()
        if isSecure { setOption("-show", "•") }
        linkValue("-textvariable", read: { text.wrappedValue }, write: { text.wrappedValue = $0 })
    }

    /// Creates a field for a number, or any other type that converts to and
    /// from a string.
    ///
    /// The value changes only when the text is valid. Invalid text turns red,
    /// and goes back to the last valid text when the field loses focus.
    ///
    /// - Parameters:
    ///   - value: The value to edit.
    ///   - format: Returns the text for a value. Defaults to its description.
    public init<Value: LosslessStringConvertible & Equatable>(
        value: Binding<Value>,
        format: @escaping @MainActor (Value) -> String = { $0.description }
    ) {
        super.init()
        linkText(to: value, parse: { Value($0) }, format: format)
    }

    /// Creates a field for a number, date, or amount, using one of
    /// Foundation's format styles.
    ///
    /// ```swift
    /// TextField(value: $price, format: .currency(code: "EUR"))
    /// TextField(value: $discount, format: .percent)
    /// TextField(value: $birthday, format: Date.FormatStyle(date: .numeric, time: .omitted))
    /// ```
    ///
    /// The value changes only when the text is valid. Invalid text turns red.
    /// When the field loses focus, it shows the value in the usual form again.
    ///
    /// The format decides what's valid. Number formats ignore anything after
    /// the number, so "12 apples" means 12.
    public init<Format: ParseableFormatStyle>(value: Binding<Format.FormatInput>, format: Format)
    where Format.FormatOutput == String, Format.FormatInput: Equatable {
        super.init()
        linkText(to: value, parse: { try? format.parseStrategy.parse($0) }, format: { format.format($0) })
    }

    /// Creates a field for a value that can be missing. An empty field means
    /// `nil`.
    ///
    /// ```swift
    /// @State var budget: Double?
    ///
    /// TextField(value: $budget, format: .number)
    /// ```
    public init<Format: ParseableFormatStyle>(value: Binding<Format.FormatInput?>, format: Format)
    where Format.FormatOutput == String, Format.FormatInput: Equatable {
        super.init()
        linkText(
            to: value,
            parse: { text in
                // The outer optional says whether the text is valid.
                if text.allSatisfy(\.isWhitespace) { return Optional<Format.FormatInput?>.some(nil) }
                guard let parsed = try? format.parseStrategy.parse(text) else { return nil }
                return Optional<Format.FormatInput?>.some(parsed)
            },
            format: { $0.map(format.format) ?? "" }
        )
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { .horizontal }
}

/// A number field with up and down buttons.
///
/// ```swift
/// @State var copies = 1
///
/// Stepper($copies, in: 1...99)
/// ```
@MainActor
public final class Stepper: EntryControl {
    override class var command: String { "ttk::spinbox" }

    /// Creates a stepper for a whole number.
    ///
    /// - Parameters:
    ///   - value: The number to edit.
    ///   - range: The numbers to allow.
    ///   - step: How much each click adds or subtracts.
    public init(_ value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1) {
        super.init()
        configure(from: range.lowerBound, to: range.upperBound, step: step)
        linkText(
            to: value,
            parse: { text in Int(text).flatMap { range.contains($0) ? $0 : nil } },
            format: { String($0) }
        )
    }

    /// Creates a stepper for a decimal number.
    ///
    /// - Parameters:
    ///   - value: The number to edit.
    ///   - range: The numbers to allow.
    ///   - step: How much each click adds or subtracts.
    ///   - decimals: How many digits to show after the decimal point.
    public init(_ value: Binding<Double>, in range: ClosedRange<Double>, step: Double, decimals: Int = 1) {
        super.init()
        configure(from: range.lowerBound, to: range.upperBound, step: step)
        setOption("-format", "%.\(decimals)f")
        linkText(
            to: value,
            parse: { text in Double(text).flatMap { range.contains($0) ? $0 : nil } },
            format: { String(format: "%.\(decimals)f", $0) }
        )
    }

    private func configure(from: any TclRepresentable, to: any TclRepresentable, step: any TclRepresentable) {
        setOption("-from", from)
        setOption("-to", to)
        setOption("-increment", step)
        columns = 8
    }
}

/// A text field with a menu of suggestions.
///
/// The user can still type anything. Use a ``Picker`` to allow only certain
/// values.
@MainActor
public final class ComboBox: EntryControl {
    override class var command: String { "ttk::combobox" }

    /// Creates a combo box. The suggestions update when their state changes.
    public init(_ text: Binding<String>, suggestions: @autoclosure @escaping @MainActor () -> [String]) {
        super.init()
        follow { [weak self] in self?.setOption("-values", suggestions()) }
        linkValue("-textvariable", read: { text.wrappedValue }, write: { text.wrappedValue = $0 })
    }
}

/// A menu for choosing one value.
///
/// ```swift
/// enum Size: CaseIterable { case small, medium, large }
/// @State var size = Size.medium
///
/// Picker(selection: $size, options: Size.allCases)
/// ```
@MainActor
public final class Picker: Widget {
    override class var command: String { "ttk::combobox" }

    private var choose: @MainActor (Int) -> Void = { _ in }
    private var selectedTitle = ""

    /// Creates a picker.
    ///
    /// - Parameters:
    ///   - selection: The chosen value.
    ///   - options: The values to choose from. Updates when its state
    ///     changes.
    ///   - title: Returns the text for a value. Defaults to its description.
    public init<Value: Equatable>(
        selection: Binding<Value>,
        options: @autoclosure @escaping @MainActor () -> [Value],
        title: @escaping @MainActor (Value) -> String = { "\($0)" }
    ) {
        super.init()
        setOption("-state", "readonly")
        follow { [weak self] in
            let titles = options().map(title)
            self?.setOption("-values", titles)
            self?.setOption("-width", min(max(8, titles.map(\.count).max() ?? 0), 40))
        }
        follow { [weak self] in
            self?.selectedTitle = title(selection.wrappedValue)
            self?.showSelection()
        }
        choose = { index in
            let options = options()
            if options.indices.contains(index) { selection.wrappedValue = options[index] }
        }
        addEventHandler(["<<ComboboxSelected>>"]) { [weak self] _ in
            guard let self, let corePath = self.corePath else { return false }
            self.choose(self.tk.run(corePath, "current").int)
            self.tk.run(corePath, "selection", "clear")
            return false
        }
    }

    private func showSelection() {
        if let corePath { tk.run(corePath, "set", selectedTitle) }
    }

    override func didRealize() {
        super.didRealize()
        showSelection()
    }
}

extension Interpreter {
    /// Lets menu shortcuts win over keys that text controls handle
    /// themselves, such as Control-O on Linux.
    func letWindowHandleKeysFirst(_ path: String) {
        let tags = run("bindtags", path).list
        guard tags.count == 4 else { return }
        run("bindtags", path, [tags[0], tags[2], tags[1], tags[3]])
    }
}
