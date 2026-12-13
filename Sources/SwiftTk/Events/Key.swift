/// A key on the keyboard.
///
/// Write letters, digits, and punctuation as strings, and use names for the
/// rest:
///
/// ```swift
/// field.on(.key("k", .control)) { _ in search() }
/// field.on(.key(.escape)) { _ in cancel() }
/// ```
public struct Key: Hashable, Sendable, ExpressibleByExtendedGraphemeClusterLiteral {
    /// Tk's name for the key.
    let keysym: String

    init(keysym: String) { self.keysym = keysym }

    /// The key that types a character.
    public init(_ character: Character) {
        if let name = Key.punctuation[character] {
            keysym = name
        } else if character.isASCII {
            keysym = String(character)
        } else {
            let code = character.unicodeScalars.first!.value
            // Latin-1 and other scripts have numbered names.
            let hex = String(code, radix: 16, uppercase: true)
            keysym = "U" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex
        }
    }

    public init(extendedGraphemeClusterLiteral value: Character) { self.init(value) }

    /// The Return or Enter key.
    public static let `return` = Key(keysym: "Return")
    /// The Tab key.
    public static let tab = Key(keysym: "Tab")
    /// The Space bar.
    public static let space = Key(keysym: "space")
    /// The Escape key.
    public static let escape = Key(keysym: "Escape")
    /// Delete on a Mac keyboard, Backspace on others.
    public static let delete = Key(keysym: "BackSpace")
    /// The key that deletes the next character.
    public static let forwardDelete = Key(keysym: "Delete")
    /// The Left Arrow key.
    public static let left = Key(keysym: "Left")
    /// The Right Arrow key.
    public static let right = Key(keysym: "Right")
    /// The Up Arrow key.
    public static let up = Key(keysym: "Up")
    /// The Down Arrow key.
    public static let down = Key(keysym: "Down")
    /// The Home key.
    public static let home = Key(keysym: "Home")
    /// The End key.
    public static let end = Key(keysym: "End")
    /// The Page Up key.
    public static let pageUp = Key(keysym: "Prior")
    /// The Page Down key.
    public static let pageDown = Key(keysym: "Next")

    /// A function key. `.function(5)` is F5.
    public static func function(_ number: Int) -> Key { Key(keysym: "F\(number)") }

    private static let punctuation: [Character: String] = [
        " ": "space", "!": "exclam", "\"": "quotedbl", "#": "numbersign", "$": "dollar",
        "%": "percent", "&": "ampersand", "'": "apostrophe", "(": "parenleft",
        ")": "parenright", "*": "asterisk", "+": "plus", ",": "comma", "-": "minus",
        ".": "period", "/": "slash", ":": "colon", ";": "semicolon", "<": "less",
        "=": "equal", ">": "greater", "?": "question", "@": "at", "[": "bracketleft",
        "\\": "backslash", "]": "bracketright", "^": "asciicircum", "_": "underscore",
        "`": "grave", "{": "braceleft", "|": "bar", "}": "braceright", "~": "asciitilde",
    ]

    /// The text that represents the key in a menu.
    var menuLabel: String {
        if keysym.count == 1 { return keysym.uppercased() }
        if let character = Key.punctuation.first(where: { $0.value == keysym })?.key, character != " " {
            return String(character)
        }
        return keysym
    }
}

/// Shift, Control, and the other modifier keys.
public struct KeyModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// The Shift key.
    public static let shift = KeyModifiers(rawValue: 1)
    /// The Control key.
    public static let control = KeyModifiers(rawValue: 2)
    /// Option on macOS, Alt on Linux.
    public static let option = KeyModifiers(rawValue: 4)
    /// Command on macOS, Super on Linux.
    public static let command = KeyModifiers(rawValue: 8)

    /// The usual key for shortcuts: Command on macOS, Control on Linux.
    @MainActor
    public static var primary: KeyModifiers {
        Runtime.shared.windowingSystem == .aqua ? .command : .control
    }
}

/// A keyboard shortcut for a menu item.
///
/// ```swift
/// MenuItem("Save", shortcut: .primary("s")) { save() }
/// MenuItem("Find", shortcut: KeyShortcut("f", [.primary, .option])) { find() }
/// ```
@MainActor
public struct KeyShortcut {
    let key: Key
    let modifiers: KeyModifiers

    /// Creates a shortcut from a key and modifier keys.
    public init(_ key: Key, _ modifiers: KeyModifiers) {
        self.key = key
        self.modifiers = modifiers
    }

    /// A key with Command on macOS, or Control on Linux.
    public static func primary(_ key: Key) -> KeyShortcut { KeyShortcut(key, .primary) }
    /// A key with Shift-Command on macOS, or Control-Shift on Linux.
    public static func primaryShift(_ key: Key) -> KeyShortcut { KeyShortcut(key, [.primary, .shift]) }

    /// The Tk event sequence for the shortcut.
    var sequence: String {
        let names = modifierNames(command: isAqua ? "Command" : "Mod4", option: isAqua ? "Option" : "Alt")
        // With Shift down a letter key reports its capital.
        let isLetter = key.keysym.count == 1 && key.keysym.first!.isLetter
        let keysym =
            isLetter ? (modifiers.contains(.shift) ? key.keysym.uppercased() : key.keysym) : key.keysym
        return "<" + (names + ["Key", keysym]).joined(separator: "-") + ">"
    }

    /// The text that represents the shortcut in a menu.
    var label: String {
        let names = modifierNames(
            command: isAqua ? "Command" : "Super", option: isAqua ? "Option" : "Alt",
            control: isAqua ? "Control" : "Ctrl")
        return (names + [key.menuLabel]).joined(separator: isAqua ? "-" : "+")
    }

    private var isAqua: Bool { Runtime.shared.windowingSystem == .aqua }

    private func modifierNames(command: String, option: String, control: String = "Control") -> [String] {
        [
            (KeyModifiers.command, command), (.control, control), (.option, option), (.shift, "Shift"),
        ].filter { modifiers.contains($0.0) }.map(\.1)
    }
}
