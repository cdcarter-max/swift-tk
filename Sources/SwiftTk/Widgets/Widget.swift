import Foundation

typealias TkOption = (name: String, value: any TclRepresentable)

/// Anything you can put in a window, such as a ``Label``, ``Button``, or
/// ``VStack``.
///
/// Widgets are objects. Keep one in a constant if you want to change it
/// later:
///
/// ```swift
/// let status = Label("Ready")
/// status.text = "Loading"
/// ```
///
/// You usually don't need to. Give the widget text that uses a ``State``, and
/// the text updates when the state changes:
///
/// ```swift
/// @State var count = 0
///
/// Label("Count: \(count)")
/// Button("Increment") { count += 1 }
/// ```
///
/// Parameters that work this way say "Updates when its state changes."
@MainActor
public class Widget {
    /// The Tk command that creates the widget.
    class var command: String { preconditionFailure("\(self) has no Tk command") }

    private static var counter = 0
    private let name: String

    /// The container the widget is in.
    public internal(set) weak var parent: Widget?

    /// The window the widget is in.
    public var window: Window? { self as? Window ?? parent?.window }

    /// The outermost Tk window of the widget.
    private(set) var path: String?
    /// The Tk window with the widget's content.
    ///
    /// This is the same as `path`, unless the widget has scroll bars around
    /// it.
    private(set) var corePath: String?

    private var options: [TkOption] = []
    private var eventHandlers: [(sequences: [String], handler: RawEventHandler)] = []
    private var effects: [Effect] = []
    private var variableLink: VariableLink?
    private var repeatingActions: [@MainActor () -> Void] = []
    private var tkActions: [@MainActor (TkWidget) throws -> Void] = []
    /// The widget's ttk style before ``style`` changes it.
    private var baseStyle: String?

    /// Callbacks to remove along with the Tk window.
    let callbacks = CallbackBag()

    var tk: Interpreter { Runtime.shared.interpreter }
    var isRealized: Bool { path != nil }

    init() {
        Widget.counter += 1
        name = "w\(Widget.counter)"
    }

    // MARK: Appearance and behavior

    /// Whether the user can interact with the widget. Disabling a container
    /// disables everything in it.
    public var isEnabled = true {
        didSet { if isEnabled != oldValue { updateEnabled() } }
    }

    /// Whether the widget is visible. Hidden widgets don't take up space.
    public var isVisible = true {
        didSet { if isVisible != oldValue { layoutOptionsDidChange() } }
    }

    /// The pointer to show over the widget, or `nil` for the usual one.
    public var cursor: Cursor? {
        didSet { setOption("-cursor", cursor?.tkName ?? "") }
    }

    /// The look of the widget, or `nil` for the theme's. This has no effect on
    /// a ``Window``, ``Canvas``, ``ScrollView``, or ``TextEditor``.
    public var style: WidgetStyle? {
        didSet { applyStyle() }
    }

    private func applyStyle() {
        guard let corePath, let baseStyle else { return }
        let name = style.map { Runtime.shared.styles.name(for: $0, basedOn: baseStyle) } ?? baseStyle
        tk.run(corePath, "configure", "-style", name)
    }

    /// The widget's size on screen, in pixels. This is zero until the widget
    /// appears.
    public var size: CGSize {
        guard let corePath else { return .zero }
        return CGSize(
            width: tk.run("winfo", "width", corePath).double,
            height: tk.run("winfo", "height", corePath).double
        )
    }

    /// Gives the widget keyboard focus, now or as soon as it appears.
    public func focus() {
        if let corePath { tk.run("focus", corePath) } else { wantsFocus = true }
    }
    private var wantsFocus = false

    // MARK: Layout

    var layout = LayoutOptions() {
        didSet { layoutOptionsDidChange() }
    }

    private func layoutOptionsDidChange() { (parent as? Container)?.layoutDidChange() }

    /// Returns the axes along which the widget expands by default.
    func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { [] }

    final func expansion(along parentAxis: Axis?) -> Axis.Set {
        layout.expansion ?? naturalExpansion(along: parentAxis)
    }

    // MARK: Options

    func option<Value>(_ name: String, default fallback: Value) -> Value {
        options.first { $0.name == name }?.value as? Value ?? fallback
    }

    /// Stores an option and, if the widget is on screen, applies it.
    func setOption(_ name: String, _ value: any TclRepresentable) {
        if let index = options.firstIndex(where: { $0.name == name }) {
            options[index].value = value
        } else {
            options.append((name, value))
        }
        applyOption(name, value)
    }

    /// Shows a changed option, if the widget is on screen.
    func applyOption(_ name: String, _ value: any TclRepresentable) {
        if let corePath { tk.run(corePath, "configure", name, value) }
    }

    /// The options to create the Tk window with. Override this to add
    /// callbacks.
    func creationOptions() -> [TkOption] { options }

    // MARK: Following state

    /// Runs `body` now, and again whenever state it read changes.
    func follow(_ body: @escaping @MainActor () -> Void) { effects.append(Effect(body)) }

    /// Connects a Tk control to a Swift value.
    ///
    /// - Parameters:
    ///   - option: The Tk option that names the linked variable.
    ///   - read: Returns the text for the current value.
    ///   - isCurrent: Returns whether Tk's text already means the current
    ///     value, even if it's written differently.
    ///   - write: Receives the text when the user changes it.
    func linkValue(
        _ option: String,
        read: @escaping @MainActor () -> String,
        isCurrent: (@MainActor (String) -> Bool)? = nil,
        write: @escaping @MainActor (String) -> Void
    ) {
        let link = VariableLink(option: option, read: read, isCurrent: isCurrent, write: write)
        variableLink = link
        follow { link.pull() }
    }

    /// Discards what the user typed and shows the linked value again.
    func resetLinkedValue() { variableLink?.pull(force: true) }

    // MARK: Events

    func addEventHandler(_ sequences: [String], _ handler: @escaping RawEventHandler) {
        eventHandlers.append((sequences, handler))
        if corePath != nil { bind(sequences, handler) }
    }

    private func bind(_ sequences: [String], _ handler: @escaping RawEventHandler) {
        guard let corePath else { return }
        let script = RawEvent.script(for: handler, in: callbacks)
        for sequence in sequences { tk.run("bind", corePath, sequence, "+" + script) }
    }

    /// Runs `action` at every multiple of `interval` while the widget is on
    /// screen.
    func addRepeatingAction(every interval: Duration, _ action: @escaping @MainActor () -> Void) {
        let start: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            let ticker = Ticker(interval: interval, action: action)
            // The callback belongs to this widget, so ticking ends when it leaves the screen.
            ticker.start(with: self.callbacks)
        }
        repeatingActions.append(start)
        if isRealized { start() }
    }

    // MARK: Reaching Tk

    /// Runs `action` whenever the Tk window has been created, and now if it
    /// exists.
    func addTkAction(_ action: @escaping @MainActor (TkWidget) throws -> Void) {
        tkActions.append(action)
        if isRealized { runTkAction(action) }
    }

    private func runTkAction(_ action: @MainActor (TkWidget) throws -> Void) {
        guard let path, let corePath else { return }
        do {
            try action(TkWidget(path: corePath, outerPath: path, callbacks: callbacks))
        } catch {
            Diagnostics.report("\(error)")
        }
    }

    /// Applies colors again that depend on the theme.
    func themeDidChange() {
        guard let corePath else { return }
        for (name, value) in options where (value as? any ThemedColor)?.dependsOnTheme ?? false {
            tk.run(corePath, "configure", name, value)
        }
    }

    // MARK: Life cycle

    /// Creates the Tk window inside the one at `parentPath`.
    final func realize(under parentPath: String) {
        precondition(!isRealized, "The widget is already on screen")
        let path = "\(parentPath).\(name)"
        variableLink?.connect()
        self.path = path
        let corePath = createWindow(at: path)
        self.corePath = corePath
        if isThemed {
            baseStyle = tk.themedStyle(of: corePath)
            if style != nil { applyStyle() }
        }
        Runtime.shared.styles.add(self)
        for (sequences, handler) in eventHandlers { bind(sequences, handler) }
        setEffectsPaused(false)
        didRealize()
        for start in repeatingActions { start() }
        for action in tkActions { runTkAction(action) }
        updateEnabled()
        if wantsFocus {
            wantsFocus = false
            focus()
        }
    }

    /// Whether the Tk widget takes its look from a ttk style.
    var isThemed: Bool { Self.command.hasPrefix("ttk::") }

    /// Creates the Tk window anew, after a change that needs a different one.
    final func recreate() {
        guard let path else { return }
        tearDown()
        tk.run("destroy", path)
        realize(under: String(path.dropLast(name.count + 1)))
        (parent as? Container)?.childWasRecreated()
    }

    /// Creates the Tk window and returns its core path.
    func createWindow(at path: String) -> String {
        createCore(at: path)
        return path
    }

    final func createCore(at path: String) {
        var options = creationOptions()
        if let variableLink { options.append((variableLink.option, variableLink.name)) }
        tk.run(words: [Self.command, path] + options.flatMap { [$0.name, $0.value] })
    }

    /// Finishes setting up a new Tk window.
    func didRealize() {}

    /// Takes the widget off screen and out of its parent. It can be added
    /// again later.
    final func detach() {
        parent = nil
        setEffectsPaused(true)
        guard let path else { return }
        tearDown()
        tk.run("destroy", path)
    }

    /// Releases everything tied to the Tk window.
    func tearDown() {
        Runtime.shared.styles.remove(self)
        path = nil
        corePath = nil
        baseStyle = nil
        callbacks.removeAll()
        variableLink?.disconnect()
    }

    func setEffectsPaused(_ isPaused: Bool) {
        for effect in effects { isPaused ? effect.pause() : effect.resume() }
    }

    private var isEffectivelyEnabled: Bool { isEnabled && (parent?.isEffectivelyEnabled ?? true) }

    final var shouldBeEnabled: Bool { isEffectivelyEnabled }

    /// Shows the widget as enabled or disabled. This works for all themed
    /// widgets.
    func updateEnabled() {
        guard let corePath else { return }
        tk.run(corePath, "state", shouldBeEnabled ? "!disabled" : "disabled")
    }
}

/// Keeps a Tk variable and a Swift value in sync.
@MainActor
private final class VariableLink {
    private static var counter = 0

    let option: String
    let name: String
    private let read: @MainActor () -> String
    private let isCurrent: (@MainActor (String) -> Bool)?
    private let write: @MainActor (String) -> Void
    private var traceID: Int?
    private var isPulling = false

    init(
        option: String, read: @escaping @MainActor () -> String,
        isCurrent: (@MainActor (String) -> Bool)?, write: @escaping @MainActor (String) -> Void
    ) {
        VariableLink.counter += 1
        name = "swifttk_value\(VariableLink.counter)"
        self.option = option
        self.read = read
        self.isCurrent = isCurrent
        self.write = write
    }

    func connect() {
        let runtime = Runtime.shared
        runtime.interpreter.setVariable(name, Effect.untracked(read))
        let id = runtime.callbacks.add { [weak self] _ in
            guard let self, !self.isPulling else { return false }
            self.write(runtime.interpreter.variable(self.name))
            return false
        }
        runtime.interpreter.traceVariable(name, id: id)
        traceID = id
    }

    func disconnect() {
        guard let traceID else { return }
        Runtime.shared.interpreter.removeVariable(name, id: traceID)
        Runtime.shared.callbacks.remove(traceID)
        self.traceID = nil
    }

    /// Updates the Tk variable from the Swift value.
    func pull(force: Bool = false) {
        let text = read()
        guard traceID != nil else { return }
        let interpreter = Runtime.shared.interpreter
        let current = interpreter.variable(name)
        if current == text { return }
        if !force, let isCurrent, isCurrent(current) { return }
        isPulling = true
        defer { isPulling = false }
        interpreter.setVariable(name, text)
    }
}
