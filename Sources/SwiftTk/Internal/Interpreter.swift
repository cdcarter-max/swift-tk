internal import CTkBridge
import Foundation

/// Runs Tk commands built from Swift values.
@MainActor
final class Interpreter {
    private let handle: OpaquePointer

    init() throws {
        var message: UnsafeMutablePointer<CChar>?
        let program = CommandLine.arguments.first ?? "swift-tk"
        guard let handle = ctk_create(program, handleCallback, &message) else {
            defer { free(message) }
            throw TkError.cannotStart(message.map { String(cString: $0) } ?? "unknown error")
        }
        self.handle = handle
    }

    /// Runs a command. If it fails, that's a bug in SwiftTk, so it goes to
    /// `Diagnostics`.
    @discardableResult
    func run(_ words: any TclRepresentable...) -> TclResult { run(words: words) }

    @discardableResult
    func run(words: [any TclRepresentable]) -> TclResult {
        do {
            return try evaluate(words)
        } catch {
            Diagnostics.report("\(error)")
            return .empty
        }
    }

    /// Runs a command that can fail for outside reasons, such as a broken
    /// image file.
    @discardableResult
    func attempt(_ words: any TclRepresentable...) throws(TkError) -> TclResult { try evaluate(words) }

    @discardableResult
    func attempt(words: [any TclRepresentable]) throws(TkError) -> TclResult { try evaluate(words) }

    private func evaluate(_ words: [any TclRepresentable]) throws(TkError) -> TclResult {
        let objects: [OpaquePointer?] = words.map { $0.tclValue.makeObject() }
        let succeeded = ctk_eval(handle, objects, Int32(objects.count))
        let result = TclResult(object: ctk_result(handle))
        guard succeeded else {
            let command = words.prefix(3).map { String(describing: $0) }.joined(separator: " ")
            throw .commandFailed("\(command): \(result.string)")
        }
        return result
    }

    // MARK: Variables

    func setVariable(_ name: String, _ value: String) {
        ctk_var_set(handle, name, value.tclValue.makeObject())
    }

    func variable(_ name: String) -> String {
        ctk_var_get(handle, name).map { TclResult(object: $0).string } ?? ""
    }

    func traceVariable(_ name: String, id: Int) { ctk_var_trace(handle, name, Int64(id)) }
    func removeVariable(_ name: String, id: Int) { ctk_var_unset(handle, name, Int64(id)) }
}

/// What a Tcl command returned.
public struct TclResult: Sendable {
    /// The result as text.
    public let string: String
    /// The result as a list. Empty if it isn't one.
    public let list: [String]

    static let empty = TclResult(string: "", list: [])

    private init(string: String, list: [String]) {
        self.string = string
        self.list = list
    }

    init(object: OpaquePointer) {
        string = copyString(object)
        var items: UnsafeMutablePointer<OpaquePointer?>?
        var count: Int32 = 0
        if ctk_list_elements(object, &items, &count), let items {
            list = (0..<Int(count)).compactMap { items[$0].map(copyString) }
        } else {
            list = []
        }
    }

    /// The result as a number, or 0 if it isn't one.
    public var double: Double { Double(string) ?? 0 }
    /// The result as a whole number, or 0 if it isn't a number.
    public var int: Int { Int(string) ?? Int(exactly: double.rounded(.towardZero)) ?? 0 }
    /// Whether the result is 1, `true`, `yes`, or `on`.
    public var bool: Bool { ["1", "true", "yes", "on"].contains(string.lowercased()) }
    var doubles: [Double] { list.map { Double($0) ?? 0 } }
}

private func copyString(_ object: OpaquePointer) -> String {
    var length = 0
    guard let bytes = ctk_obj_copy_string(object, &length) else { return "" }
    defer { free(bytes) }
    return bytes.withMemoryRebound(to: UInt8.self, capacity: length) {
        String(decoding: UnsafeBufferPointer(start: $0, count: length), as: UTF8.self)
    }
}

/// Receives every call from Tk and passes it to the right closure.
private func handleCallback(
    id: Int64, arguments: UnsafePointer<OpaquePointer?>?, count: Int32
) -> Bool {
    let strings = (0..<Int(count)).compactMap { arguments?[$0].map(copyString) }
    // Tk only ever calls back from the event loop, which runs on the main thread.
    return MainActor.assumeIsolated { Runtime.shared.callbacks.call(Int(id), strings) }
}

/// Reports errors that an app can't handle.
@MainActor
enum Diagnostics {
    static var handler: (String) -> Void = { message in
        FileHandle.standardError.write(Data("SwiftTk: \(message)\n".utf8))
    }

    static func report(_ message: String) { handler(message) }
}
