internal import CTkBridge
import Foundation

/// A value that can be one word of a Tk command.
///
/// Each word is passed as a separate Tcl object, so nothing needs quoting and
/// Tcl never runs text from the user.
protocol TclRepresentable {
    @MainActor var tclValue: TclValue { get }
}

enum TclValue: TclRepresentable {
    case string(String)
    case int(Int)
    case double(Double)
    case list([TclValue])

    var tclValue: TclValue { self }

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

extension String: TclRepresentable { var tclValue: TclValue { .string(self) } }
extension Int: TclRepresentable { var tclValue: TclValue { .int(self) } }
extension Double: TclRepresentable { var tclValue: TclValue { .double(self) } }
extension CGFloat: TclRepresentable { var tclValue: TclValue { .double(Double(self)) } }
extension Bool: TclRepresentable { var tclValue: TclValue { .int(self ? 1 : 0) } }
extension Array: TclRepresentable where Element: TclRepresentable {
    var tclValue: TclValue { .list(map(\.tclValue)) }
}
extension CGPoint: TclRepresentable { var tclValue: TclValue { [x, y].tclValue } }
