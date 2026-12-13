import Foundation

/// An app with a graphical interface.
///
/// Mark your app with `@main`, and return its first window from `body`:
///
/// ```swift
/// import SwiftTk
///
/// @main
/// struct Counter: App {
///     @State var count = 0
///
///     var body: Window {
///         Window("Counter") {
///             Label("Count: \(count)")
///             Button("Increment") { count += 1 }
///         }
///     }
/// }
/// ```
///
/// `body` runs once, when the app starts. After that, widgets update when the
/// ``State`` they use changes.
///
/// The app quits when its last window closes.
@MainActor
public protocol App {
    /// Creates the app, before any window opens.
    init()
    /// The window to open at launch.
    var body: Window { get }
}

extension App {
    /// Runs the app until it quits. `@main` calls this for you.
    public static func main() {
        do {
            try Runtime.start()
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            exit(EXIT_FAILURE)
        }
        let app = Self()
        app.body.show()
        Runtime.shared.run()
    }

    /// Quits the app without checking ``Window/shouldClose(_:)``.
    public static func quit() { Runtime.shared.quit() }

    /// Quits the app without checking ``Window/shouldClose(_:)``.
    public func quit() { Self.quit() }
}
