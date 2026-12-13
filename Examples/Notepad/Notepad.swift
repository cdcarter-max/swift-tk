import SwiftTk

/// A text editor with menus, keyboard shortcuts, and file dialogs.
@main
struct Notepad: App {
    @State var text = ""
    @State var savedText = ""
    @State var file: URL?
    @State var wrapsLines = true
    @State var fontSize = 13

    var hasChanges: Bool { text != savedText }
    var fileName: String { file?.lastPathComponent ?? "Untitled" }

    var body: Window {
        let editor = TextEditor($text)
        return Window("\(fileName)\(hasChanges ? " — Edited" : "")", width: 640, height: 480, spacing: 0, padding: 0) {
            editor
                .set(\.font, to: .monospaced.size(fontSize))
                .set(\.wrapping, to: wrapsLines ? .word : .none)
            HStack {
                Label("Words: \(text.split(whereSeparator: \.isWhitespace).count)", font: .caption)
                Spacer()
                Label("Characters: \(text.count)", font: .caption)
            }
            .expand(.horizontal)
            .padding(6)
        }
        .set(\.hasUnsavedChanges, to: hasChanges)
        .set(\.documentURL, to: file)
        .shouldClose(confirmDiscarding)
        .menuBar {
            Menu("File") {
                MenuItem("New", shortcut: .primary("n"), action: new)
                MenuItem("Open…", shortcut: .primary("o"), action: open)
                MenuDivider()
                MenuItem("Save", shortcut: .primary("s"), isEnabled: hasChanges) { _ = save() }
                MenuItem("Save As…", shortcut: .primaryShift("s")) { _ = saveAs() }
                MenuDivider()
                MenuItem("Print…", shortcut: .primary("p"), isEnabled: Dialog.canPrint) { print(editor) }
            }
            EditCommand.menu()
            Menu("View") {
                MenuToggle("Wrap Lines", isOn: $wrapsLines)
                Menu("Font Size") {
                    MenuPicker(selection: $fontSize, options: [11, 13, 16, 20]) { "\($0) points" }
                }
            }
        }
    }

    func new() {
        guard confirmDiscarding() else { return }
        (text, savedText, file) = ("", "", nil)
    }

    func open() {
        guard confirmDiscarding(), let url = Dialog.openFile(types: [.text, .any]) else { return }
        read(url)
    }

    /// Opens a file from the Finder, or one named on the command line on Linux.
    func openFiles(_ files: [URL]) {
        if confirmDiscarding() { read(files[0]) }
    }

    func print(_ editor: TextEditor) {
        do {
            try Dialog.print(editor)
        } catch {
            Dialog.alert("The text couldn't be printed.", detail: "\(error)", kind: .error)
        }
    }

    func read(_ url: URL) {
        do {
            text = try String(contentsOf: url, encoding: .utf8)
            savedText = text
            file = url
        } catch {
            Dialog.alert("The file couldn't be opened.", detail: error.localizedDescription, kind: .error)
        }
    }

    func save() -> Bool {
        guard let file else { return saveAs() }
        return write(to: file)
    }

    func saveAs() -> Bool {
        guard let url = Dialog.saveFile(suggestedName: file?.lastPathComponent ?? "Untitled.txt", types: [.text, .any])
        else { return false }
        return write(to: url)
    }

    func write(to url: URL) -> Bool {
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            savedText = text
            file = url
            return true
        } catch {
            Dialog.alert("The file couldn't be saved.", detail: error.localizedDescription, kind: .error)
            return false
        }
    }

    /// Asks the user to save any changes. Returns `true` if the document can be replaced.
    func confirmDiscarding() -> Bool {
        guard hasChanges else { return true }
        switch Dialog.ask("Save the changes to \(fileName)?") {
        case .yes: return save()
        case .no: return true
        case .cancel: return false
        }
    }
}
