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

    /// The settings window, if the app has one. It's created once, when the
    /// app starts.
    ///
    /// ```swift
    /// var settings: Window? {
    ///     Window("Settings") { Checkbox("Play sounds", isOn: $playsSounds) }
    /// }
    /// ```
    ///
    /// On macOS, this turns on the Settings item in the app menu. Linux has no
    /// such menu, so add an item of your own that calls `showSettings()`.
    ///
    /// The type must be `Window?`, not `Window`.
    var settings: Window? { get }

    /// Opens files the user chose outside the app. Does nothing by default.
    ///
    /// ```swift
    /// func openFiles(_ files: [URL]) {
    ///     text = (try? String(contentsOf: files[0], encoding: .utf8)) ?? ""
    /// }
    /// ```
    ///
    /// On macOS, these are files opened from the Finder or dropped on the
    /// Dock icon. Your app needs a bundle whose `Info.plist` lists the types
    /// in `CFBundleDocumentTypes`.
    ///
    /// On Linux, these are the existing files named on the command line, which
    /// is how file managers pass them.
    func openFiles(_ files: [URL])
}

extension App {
    public var settings: Window? { nil }
    public func openFiles(_ files: [URL]) {}

    /// Opens the ``settings`` window, if there is one.
    public static func showSettings() { Runtime.shared.settingsWindow?.show() }

    /// Opens the ``settings`` window, if there is one.
    public func showSettings() { Self.showSettings() }

    /// Runs the app until it quits. `@main` calls this for you.
    public static func main() {
        do {
            try Runtime.start()
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            exit(EXIT_FAILURE)
        }
        Self().launch()
        Runtime.shared.run()
    }

    /// Opens the first window and connects the app to the system.
    func launch() {
        let runtime = Runtime.shared
        runtime.settingsWindow = settings
        body.show()
        runtime.openFilesHandler = { files in openFiles(files) }
        if runtime.windowingSystem == .x11 { runtime.openFiles(Self.files(in: CommandLine.arguments.dropFirst())) }
    }

    /// Returns the arguments that name existing files.
    static func files(in arguments: some Sequence<String>) -> [URL] {
        arguments.compactMap { argument in
            let url = argument.hasPrefix("file://") ? URL(string: argument) : URL(fileURLWithPath: argument)
            guard !argument.hasPrefix("-"), let url, FileManager.default.fileExists(atPath: url.path) else { return nil }
            return url
        }
    }

    /// Quits the app without checking ``Window/shouldClose(_:)``.
    public static func quit() { Runtime.shared.quit() }

    /// Quits the app without checking ``Window/shouldClose(_:)``.
    public func quit() { Self.quit() }
}
