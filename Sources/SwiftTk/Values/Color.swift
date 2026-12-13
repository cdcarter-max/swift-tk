import Foundation

/// A color.
///
/// Colors named after their use, such as ``text`` and ``accent``, match the
/// theme, including dark mode on macOS. The others always look the same.
public struct Color: Hashable, Sendable {
    enum Storage: Hashable, Sendable {
        case rgb(red: Double, green: Double, blue: Double)
        case role(Role)
    }

    enum Role: Hashable, Sendable { case text, secondaryText, textBackground, windowBackground, accent }

    let storage: Storage

    private init(_ storage: Storage) { self.storage = storage }

    /// Creates a color from red, green, and blue, each from 0 to 1.
    public init(red: Double, green: Double, blue: Double) {
        func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }
        storage = .rgb(red: clamp(red), green: clamp(green), blue: clamp(blue))
    }

    /// Creates a color from a hex code, such as `0xFF8800` for orange.
    public init(hex: UInt32) {
        func component(_ shift: UInt32) -> Double { Double((hex >> shift) & 0xFF) / 255 }
        self.init(red: component(16), green: component(8), blue: component(0))
    }

    /// Creates a gray, from 0 (black) to 1 (white).
    public init(white: Double) { self.init(red: white, green: white, blue: white) }

    /// Creates a color from hue, saturation, and brightness, each from 0 to
    /// 1.
    public init(hue: Double, saturation: Double, brightness: Double) {
        let sector = (hue - hue.rounded(.down)) * 6
        func channel(_ offset: Double) -> Double {
            let k = (offset + sector).truncatingRemainder(dividingBy: 6)
            return brightness * (1 - saturation * max(0, min(k, 4 - k, 1)))
        }
        self.init(red: channel(5), green: channel(3), blue: channel(1))
    }

    // MARK: Colors that depend on the theme

    /// For normal text.
    public static let text = Color(.role(.text))
    /// For less important text, such as captions.
    public static let secondaryText = Color(.role(.secondaryText))
    /// For the background of text fields and tables.
    public static let textBackground = Color(.role(.textBackground))
    /// For the background of windows.
    public static let windowBackground = Color(.role(.windowBackground))
    /// For selections and highlights.
    public static let accent = Color(.role(.accent))

    // MARK: Fixed colors

    /// Black.
    public static let black = Color(white: 0)
    /// White.
    public static let white = Color(white: 1)
    /// Gray.
    public static let gray = Color(hex: 0x8E8E93)
    /// Red.
    public static let red = Color(hex: 0xFF3B30)
    /// Orange.
    public static let orange = Color(hex: 0xFF9500)
    /// Yellow.
    public static let yellow = Color(hex: 0xFFCC00)
    /// Green.
    public static let green = Color(hex: 0x34C759)
    /// Teal.
    public static let teal = Color(hex: 0x30B0C7)
    /// Blue.
    public static let blue = Color(hex: 0x007AFF)
    /// Indigo.
    public static let indigo = Color(hex: 0x5856D6)
    /// Purple.
    public static let purple = Color(hex: 0xAF52DE)
    /// Pink.
    public static let pink = Color(hex: 0xFF2D55)
    /// Brown.
    public static let brown = Color(hex: 0xA2845E)
}

/// An option value that may have to be applied again in another theme.
protocol ThemedColor {
    var dependsOnTheme: Bool { get }
}

extension Color: ThemedColor {}

extension Color: TclRepresentable {
    public var tclValue: TclValue {
        switch storage {
        case .rgb(let red, let green, let blue):
            let digits = [red, green, blue].map { channel in
                let hex = String(Int((channel * 255).rounded()), radix: 16)
                return hex.count == 1 ? "0" + hex : hex
            }
            return .string("#" + digits.joined())
        case .role(let role):
            return .string(role.tkName)
        }
    }

    var dependsOnTheme: Bool { if case .role = storage { true } else { false } }

    /// Creates a color from a string in the form `#rrggbb`.
    init?(tkHex: String) {
        guard tkHex.count == 7, tkHex.first == "#", let hex = UInt32(tkHex.dropFirst(), radix: 16)
        else { return nil }
        self.init(hex: hex)
    }
}

extension Color.Role {
    @MainActor
    fileprivate var tkName: String {
        switch Theme.current {
        case .aqua:
            // Dynamic system colors, which Tk updates when the appearance changes.
            switch self {
            case .text: return "systemTextColor"
            case .secondaryText: return "systemSecondaryLabelColor"
            case .textBackground: return "systemTextBackgroundColor"
            case .windowBackground: return "systemWindowBackgroundColor"
            case .accent: return "systemControlAccentColor"
            }
        default:
            switch self {
            case .text: return Self.themeColor(".", "-foreground", default: "#000000")
            case .secondaryText: return "#808080"
            case .textBackground: return Self.themeColor("TEntry", "-fieldbackground", default: "#ffffff")
            case .windowBackground: return Self.themeColor(".", "-background", default: "#d9d9d9")
            case .accent: return Self.themeColor(".", "-selectbackground", state: "focus", default: "#4a6984")
            }
        }
    }

    @MainActor
    private static func themeColor(_ style: String, _ option: String, state: String = "", default fallback: String) -> String {
        let color = Runtime.shared.interpreter.run("ttk::style", "lookup", style, option, state).string
        return color.isEmpty ? fallback : color
    }
}
