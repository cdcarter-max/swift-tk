internal import CTkBridge
import Foundation

/// A value you can pass to ``Tcl``, such as a `String`, `Int`, or ``Color``.
///
/// Each value becomes one word of the command, so nothing needs quoting and
/// Tcl never runs text from the user.
public protocol TclRepresentable {
    /// The value to pass to Tcl.
    @MainActor var tclValue: TclValue { get }
}

/// A Tcl value. Use this for lists that mix types:
///
/// ```swift
/// TclValue.list([.string("Helvetica"), .int(12)])
/// ```
public enum TclValue: TclRepresentable, Hashable, Sendable {
    /// Text.
    case string(String)
    /// A whole number.
    case int(Int)
    /// A floating-point number.
    case double(Double)
    /// A list.
    case list([TclValue])

    public var tclValue: TclValue { self }

    static func words(_ items: any TclRepresentable...) -> TclValueList { TclValueList(items) }

    /// Creates a Tcl object, which the caller must pass on to Tcl.
    func makeObject() -> OpaquePointer {
        switch self {
        case .string(var text):
            return text.withUTF8 { bytes in
                bytes.withMemoryRebound(to: CChar.self) { ctk_obj_string($0.baseAddress, $0.count) }
            }
        case .int(let value):
            return ctk_obj_int(Int64(value))
        case .double(let value):
            return ctk_obj_double(value)
        case .list(let items):
            let objects: [OpaquePointer?] = items.map { $0.makeObject() }
            return ctk_obj_list(objects, Int32(objects.count))
        }
    }
}

/// A list that can mix types.
struct TclValueList: TclRepresentable {
    let items: [any TclRepresentable]
    init(_ items: [any TclRepresentable]) { self.items = items }
    var tclValue: TclValue { .list(items.map(\.tclValue)) }
}

extension String: TclRepresentable { public var tclValue: TclValue { .string(self) } }
extension Int: TclRepresentable { public var tclValue: TclValue { .int(self) } }
extension Double: TclRepresentable { public var tclValue: TclValue { .double(self) } }
extension CGFloat: TclRepresentable { public var tclValue: TclValue { .double(Double(self)) } }
extension Bool: TclRepresentable { public var tclValue: TclValue { .int(self ? 1 : 0) } }
extension Array: TclRepresentable where Element: TclRepresentable {
    public var tclValue: TclValue { .list(map(\.tclValue)) }
}
extension CGPoint: TclRepresentable { public var tclValue: TclValue { [x, y].tclValue } }
