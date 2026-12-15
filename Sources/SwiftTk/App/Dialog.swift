import Foundation

/// Standard dialogs for messages, questions, files, and colors.
///
/// Each method waits for the user and returns their answer:
///
/// ```swift
/// if Dialog.confirm("Delete \(file.name)?", detail: "You can't undo this.") {
///     delete(file)
/// }
///
/// if let url = Dialog.openFile(types: [.image]) {
///     show(url)
/// }
/// ```
///
/// - Note: Windows keep updating while a dialog is open, but `@MainActor`
///   tasks wait until it closes.
@MainActor
public enum Dialog {
    /// The kind of message, which sets the icon.
    public enum Kind: String, Sendable {
        /// General information.
        case info
        /// A warning.
        case warning
        /// An error.
        case error
    }

    /// The answer to a question asked with ``Dialog/ask(_:detail:)``.
    public enum Answer: String, Sendable {
        /// The user chose Yes.
        case yes
        /// The user chose No.
        case no
        /// The user chose Cancel.
        case cancel
    }

    // MARK: Messages

    /// Shows a message with an OK button.
    ///
    /// `detail` appears below the message.
    public static func alert(_ message: String, detail: String = "", kind: Kind = .info) {
        _ = messageBox(message, detail: detail, icon: kind.rawValue, buttons: "ok")
    }

    /// Shows an error with an OK button.
    ///
    /// ```swift
    /// do {
    ///     try text.write(to: url, atomically: true, encoding: .utf8)
    /// } catch {
    ///     Dialog.alert(error)
    /// }
    /// ```
    ///
    /// For your own errors, adopt Foundation's `LocalizedError` to choose the
    /// text.
    public static func alert(_ error: any Error) {
        let (message, detail) = texts(for: error)
        alert(message, detail: detail, kind: .error)
    }

    static func texts(for error: any Error) -> (message: String, detail: String) {
        let error = error as NSError
        let details = [error.localizedFailureReason, error.localizedRecoverySuggestion].compactMap { $0 }
        // The description often ends with the reason already.
        return (
            error.localizedDescription,
            details.filter { !error.localizedDescription.contains($0) }.joined(separator: "\n")
        )
    }

    /// Asks the user to choose OK or Cancel.
    ///
    /// - Returns: `true` for OK.
    public static func confirm(_ message: String, detail: String = "") -> Bool {
        messageBox(message, detail: detail, icon: "question", buttons: "okcancel") == "ok"
    }

    /// Asks the user to choose Yes, No, or Cancel.
    public static func ask(_ message: String, detail: String = "") -> Answer {
        Answer(rawValue: messageBox(message, detail: detail, icon: "question", buttons: "yesnocancel")) ?? .cancel
    }

    private static func messageBox(_ message: String, detail: String, icon: String, buttons: String) -> String {
        run("tk_messageBox", ["-message", message, "-detail", detail, "-icon", icon, "-type", buttons]).string
    }

    // MARK: Files

    /// Asks the user to choose a file.
    ///
    /// - Parameters:
    ///   - title: The title of the dialog.
    ///   - types: The types of file to allow. Leave this empty to allow any
    ///     file.
    /// - Returns: The file, or `nil` if the user cancels.
    public static func openFile(title: String = "Open", types: [FileType] = []) -> URL? {
        url(run("tk_getOpenFile", ["-title", title] + options(types)).string)
    }

    /// Asks the user to choose one or more files.
    ///
    /// - Parameters:
    ///   - title: The title of the dialog.
    ///   - types: The types of file to allow. Leave this empty to allow any
    ///     file.
    /// - Returns: The files. The array is empty if the user cancels.
    public static func openFiles(title: String = "Open", types: [FileType] = []) -> [URL] {
        run("tk_getOpenFile", ["-title", title, "-multiple", true] + options(types)).list.compactMap(url)
    }

    /// Asks the user where to save a file.
    ///
    /// If the file exists, the dialog asks before replacing it. It only
    /// returns the location; your code writes the file.
    ///
    /// - Parameters:
    ///   - title: The title of the dialog.
    ///   - suggestedName: The file name to start with.
    ///   - types: The types of file to offer. Leave this empty to allow any
    ///     type.
    /// - Returns: The chosen location, or `nil` if the user cancels.
    public static func saveFile(
        title: String = "Save", suggestedName: String = "", types: [FileType] = []
    ) -> URL? {
        url(run("tk_getSaveFile", ["-title", title, "-initialfile", suggestedName] + options(types)).string)
    }

    /// Asks the user to choose a folder.
    ///
    /// - Returns: The folder, or `nil` if the user cancels.
    public static func chooseFolder(title: String = "Choose a Folder") -> URL? {
        url(run("tk_chooseDirectory", ["-title", title, "-mustexist", true]).string)
    }

    // MARK: Colors

    /// Asks the user to choose a color.
    ///
    /// - Parameters:
    ///   - title: The title of the dialog.
    ///   - initial: The color to start with.
    /// - Returns: The color, or `nil` if the user cancels.
    public static func chooseColor(title: String = "Choose a Color", initial: Color? = nil) -> Color? {
        var options: [any TclRepresentable] = ["-title", title]
        if let initial { options += ["-initialcolor", initial] }
        return Color(tkHex: run("tk_chooseColor", options).string)
    }

    // MARK: Helpers

    private static func run(_ command: String, _ options: [any TclRepresentable]) -> TclResult {
        let parent = Runtime.shared.frontWindow?.path ?? "."
        return Runtime.shared.interpreter.run(words: [command, "-parent", parent] + options)
    }

    private static func options(_ types: [FileType]) -> [any TclRepresentable] {
        types.isEmpty ? [] : ["-filetypes", types]
    }

    private static func url(_ path: String) -> URL? { path.isEmpty ? nil : URL(fileURLWithPath: path) }
}

/// A type of file to offer in a file dialog.
///
/// ```swift
/// let csv = FileType("Spreadsheets", extensions: ["csv", "tsv"])
/// let url = Dialog.openFile(types: [csv, .any])
/// ```
public struct FileType: Sendable {
    let name: String
    let extensions: [String]

    /// Creates a file type.
    ///
    /// - Parameters:
    ///   - name: The name to show in the dialog.
    ///   - extensions: File name extensions, without the dot.
    public init(_ name: String, extensions: [String]) {
        self.name = name
        self.extensions = extensions
    }

    /// Any file.
    public static let any = FileType("All Files", extensions: ["*"])
    /// Plain text and Markdown files.
    public static let text = FileType("Text", extensions: ["txt", "md", "text"])
    /// PNG and GIF images.
    public static let image = FileType("Images", extensions: ["png", "gif"])
}

extension FileType: TclRepresentable {
    public var tclValue: TclValue {
        .list([.string(name), .list(extensions.map { .string($0 == "*" ? "*" : ".\($0)") })])
    }
}
