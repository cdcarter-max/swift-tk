import Foundation

/// The desktop the app runs on.
@MainActor
public enum Desktop {
    /// Opens a web page, file, or folder in its usual app.
    ///
    /// ```swift
    /// Desktop.open(URL(string: "https://swift.org")!)
    /// ```
    ///
    /// Check where a URL comes from before you open it. A `file` URL can start
    /// an app.
    ///
    /// - Returns: `false` if the URL has no scheme, such as `https`, or there's
    ///   no way to open it. `true` doesn't mean that an app accepted it.
    @discardableResult
    public static func open(_ url: URL) -> Bool { opener(url) }

    /// Replaced in tests.
    static var opener: @MainActor (URL) -> Bool = { url in
        // With a scheme, the URL can't be mistaken for a command-line option.
        guard url.scheme != nil else { return false }
        let process = Process()
        #if os(macOS)
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = [url.absoluteString]
        #else
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["xdg-open", url.absoluteString]
        #endif
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return (try? process.run()) != nil
    }

    /// Opens a link that was clicked in some text. The text may come from
    /// anywhere, so this leaves out links that could start an app.
    static func openLink(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme) else { return }
        open(url)
    }
}
