import Foundation

/// An error from Tk. Each case carries an explanation.
public enum TkError: Error, CustomStringConvertible, Sendable {
    /// Tk couldn't start, usually because there's no display.
    case cannotStart(String)
    /// The image couldn't be read, or its format isn't supported.
    case invalidImage(String)
    /// The image couldn't be saved.
    case cannotSaveImage(String)
    /// Tk rejected a command, such as one you passed to ``Tcl``, or can't run it
    /// now.
    case commandFailed(String)

    public var description: String {
        switch self {
        case .cannotStart(let reason): "Tk could not start: \(reason)"
        case .invalidImage(let reason): "The image could not be loaded: \(reason)"
        case .cannotSaveImage(let reason): "The image could not be saved: \(reason)"
        case .commandFailed(let reason): "Tk command failed: \(reason)"
        }
    }

    /// The explanation on its own.
    var reason: String {
        switch self {
        case .cannotStart(let reason), .invalidImage(let reason), .cannotSaveImage(let reason), .commandFailed(let reason): reason
        }
    }
}

extension TkError: LocalizedError {
    public var errorDescription: String? { description }
}
