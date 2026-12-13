import Foundation

/// Handles an event. Returns `true` to stop anything else from handling it.
typealias RawEventHandler = @MainActor (RawEvent) -> Bool

/// An event as Tk describes it, in text.
struct RawEvent {
    /// What to ask Tk for, in the order the properties read it.
    private static let fields = "%W %T %x %y %X %Y %s %w %h %K %A %D %b"

    private let values: [String]

    init?(_ values: [String]) {
        guard values.count == 13 else { return nil }
        self.values = values
    }

    /// Returns a binding script that calls the given handler.
    @MainActor
    static func script(for handler: @escaping RawEventHandler, in callbacks: CallbackBag) -> String {
        let id = callbacks.add { values in RawEvent(values).map(handler) ?? false }
        return "\(callbackCommand) \(id) \(fields)\n"
    }

    var window: String { values[0] }
    private var type: Int { Int(values[1]) ?? 0 }
    private func number(_ index: Int) -> Double { Double(values[index]) ?? 0 }

    /// Whether the event concerns only the Tk window it was sent to.
    var isAboutOneWindow: Bool {
        let enter = 7, leave = 8, focusIn = 9, focusOut = 10, configure = 22
        return [enter, leave, focusIn, focusOut, configure].contains(type)
    }

    var isButtonPress: Bool { type == 4 }

    var location: CGPoint { CGPoint(x: number(2), y: number(3)) }
    var size: CGSize { CGSize(width: number(7), height: number(8)) }

    @MainActor
    var modifiers: KeyModifiers {
        // For events without a state, Tk supplies "??" or the name of a detail.
        let state = Int(values[6]) ?? 0
        var modifiers: KeyModifiers = []
        if state & 0x1 != 0 { modifiers.insert(.shift) }
        if state & 0x4 != 0 { modifiers.insert(.control) }
        switch Runtime.shared.windowingSystem {
        case .aqua:
            if state & 0x8 != 0 { modifiers.insert(.command) }
            if state & 0x10 != 0 { modifiers.insert(.option) }
        case .x11:
            if state & 0x8 != 0 { modifiers.insert(.option) }
            if state & 0x40 != 0 { modifiers.insert(.command) }
        }
        return modifiers
    }

    @MainActor
    var mouseEvent: MouseEvent {
        MouseEvent(
            location: location,
            screenLocation: CGPoint(x: number(4), y: number(5)),
            modifiers: modifiers
        )
    }

    @MainActor
    var keyEvent: KeyEvent {
        KeyEvent(key: Key(keysym: values[9]), characters: values[10], modifiers: modifiers)
    }

    // MARK: Scrolling

    private static let touchpadScroll = 39

    @MainActor
    static var scrollSequences: [String] {
        switch (Runtime.shared.windowingSystem, tclMajorVersion >= 9) {
        case (.aqua, false): ["<MouseWheel>", "<Shift-MouseWheel>"]
        case (.x11, false): ["<Button-4>", "<Button-5>", "<Shift-Button-4>", "<Shift-Button-5>"]
        case (_, true): ["<MouseWheel>", "<Shift-MouseWheel>", "<TouchpadScroll>"]
        }
    }

    /// The scroll distance, roughly in pixels.
    @MainActor
    var scrollEvent: ScrollEvent? {
        if type == RawEvent.touchpadScroll {
            // Both distances are packed into one number as signed 16-bit halves.
            let packed = Int(values[11]) ?? 0
            return ScrollEvent(
                deltaX: Double(Int16(truncatingIfNeeded: packed >> 16)),
                deltaY: Double(Int16(truncatingIfNeeded: packed))
            )
        }
        let lines =
            if isButtonPress {
                // X11 used to report the wheel as two extra mouse buttons.
                number(12) == 4 ? 3.0 : -3.0
            } else {
                tclMajorVersion >= 9 ? number(11) / 40 : number(11)
            }
        let pixels = lines * 12
        return modifiers.contains(.shift)
            ? ScrollEvent(deltaX: pixels, deltaY: 0)
            : ScrollEvent(deltaX: 0, deltaY: pixels)
    }
}
