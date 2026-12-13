import Foundation

/// Something a widget can respond to, such as a click or a key press.
///
/// Pass one to ``Modifiable/on(_:preventDefault:perform:)``. Your action
/// receives the details, such as a ``MouseEvent`` or ``KeyEvent``:
///
/// ```swift
/// canvas.on(.click) { mouse in print(mouse.location) }
/// field.on(.keyPress) { event in print(event.characters) }
/// ```
public struct EventKind<Payload> {
    let sequences: @MainActor () -> [String]
    let decode: @MainActor (RawEvent) -> Payload?

    init(_ sequences: @escaping @MainActor () -> [String], decode: @escaping @MainActor (RawEvent) -> Payload?) {
        self.sequences = sequences
        self.decode = decode
    }

    init(_ sequence: String, decode: @escaping @MainActor (RawEvent) -> Payload?) {
        self.init({ [sequence] }, decode: decode)
    }

    /// Returns a handler that decodes an event and passes it to `action`.
    ///
    /// A window also receives events from the widgets inside it. For events
    /// that concern only one Tk window, such as `resize`, the handler ignores
    /// those.
    @MainActor
    func handler(
        preventDefault: Bool, _ action: @escaping @MainActor (Payload) -> Void,
        target: @escaping @MainActor () -> String?
    ) -> RawEventHandler {
        { event in
            if event.isAboutOneWindow, let target = target(), event.window != target { return false }
            guard let payload = decode(event) else { return false }
            action(payload)
            return preventDefault
        }
    }
}

// MARK: - Mouse

/// Where the pointer was, and which modifier keys were down.
public struct MouseEvent: Sendable {
    /// The position in the widget, from its top left corner.
    public let location: CGPoint
    /// The position on the screen.
    public let screenLocation: CGPoint
    /// The modifier keys that were down.
    public let modifiers: KeyModifiers
}

extension EventKind where Payload == MouseEvent {
    private static func mouse(_ sequence: String) -> Self { Self(sequence) { $0.mouseEvent } }

    /// The main mouse button goes down.
    public static var click: Self { mouse("<Button-1>") }
    /// The main mouse button is double-clicked.
    public static var doubleClick: Self { mouse("<Double-Button-1>") }
    /// The pointer moves with the main mouse button down.
    public static var drag: Self { mouse("<B1-Motion>") }
    /// The main mouse button goes up.
    public static var release: Self { mouse("<ButtonRelease-1>") }
    /// The pointer moves.
    public static var move: Self { mouse("<Motion>") }
    /// The pointer enters the widget.
    public static var enter: Self { mouse("<Enter>") }
    /// The pointer leaves the widget.
    public static var leave: Self { mouse("<Leave>") }

    /// The right mouse button goes down. Control-click works too on macOS.
    public static var rightClick: Self {
        Self({
            guard Runtime.shared.windowingSystem == .aqua else { return ["<Button-3>"] }
            // Tk 9 changed the number of the right button on macOS.
            return [tclMajorVersion >= 9 ? "<Button-3>" : "<Button-2>", "<Control-Button-1>"]
        }) { $0.mouseEvent }
    }
}

/// How far the user scrolled.
public struct ScrollEvent: Sendable {
    /// How far left, in pixels. Negative means right.
    public let deltaX: Double
    /// How far up, in pixels. Negative means down.
    public let deltaY: Double
}

extension EventKind where Payload == ScrollEvent {
    /// The user scrolls with a mouse wheel or trackpad.
    public static var scroll: Self {
        Self({ RawEvent.scrollSequences }) { $0.scrollEvent }
    }
}

// MARK: - Keyboard

/// Which key was pressed or released.
public struct KeyEvent: Sendable {
    /// The key.
    public let key: Key
    /// The text the key types. Empty for keys like the arrows.
    public let characters: String
    /// The modifier keys that were down.
    public let modifiers: KeyModifiers
}

extension EventKind where Payload == KeyEvent {
    /// Any key goes down.
    public static var keyPress: Self { Self("<KeyPress>") { $0.keyEvent } }
    /// Any key goes up.
    public static var keyRelease: Self { Self("<KeyRelease>") { $0.keyEvent } }

    /// A certain key goes down with these modifier keys. Others may be down
    /// too.
    public static func key(_ key: Key, _ modifiers: KeyModifiers = []) -> Self {
        Self({ [KeyShortcut(key, modifiers).sequence] }) { $0.keyEvent }
    }
}

// MARK: - Other

extension EventKind where Payload == Void {
    /// The widget gets keyboard focus.
    public static var focus: Self { Self("<FocusIn>") { _ in () } }
    /// The widget loses keyboard focus.
    public static var blur: Self { Self("<FocusOut>") { _ in () } }
}

extension EventKind where Payload == CGSize {
    /// The widget changes size. Your action receives the new size, in pixels.
    public static var resize: Self { Self("<Configure>") { $0.size } }
}
