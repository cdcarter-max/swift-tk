internal import CTkBridge
import Dispatch
import Foundation

/// The running Tk, with its interpreter, callbacks, and open windows.
@MainActor
final class Runtime {
    private static var current: Runtime?

    /// The runtime. Tk starts the first time you use it.
    static var shared: Runtime {
        do {
            return try start()
        } catch {
            fatalError("SwiftTk: \(error)")
        }
    }

    static var isStarted: Bool { current != nil }

    @discardableResult
    static func start() throws -> Runtime {
        if let current { return current }
        let runtime = try Runtime()
        current = runtime
        runtime.configure()
        return runtime
    }

    /// Forgets this Tk, so that the next use starts a new one.
    ///
    /// This is only for tests. Tk has to stay on one thread, but a test
    /// runner can switch threads.
    static func abandon() { current = nil }

    let interpreter: Interpreter
    let callbacks = CallbackRegistry()
    let styles = StyleRegistry()
    private(set) lazy var windowingSystem = WindowingSystem(interpreter.run("tk", "windowingsystem").string)
    private(set) var openWindows: [Window] = []
    private var isQuitting = false
    private var isIdleFlushScheduled = false
    private lazy var idleCallback = callbacks.add { [weak self] _ in
        self?.isIdleFlushScheduled = false
        Scheduler.flush()
        return false
    }

    /// The window that the Settings item in the macOS app menu opens.
    var settingsWindow: Window? {
        didSet { updateSettingsCommand() }
    }
    private lazy var settingsCallback = callbacks.add { [weak self] _ in
        self?.settingsWindow?.show()
        return false
    }

    /// Opens files from outside the app. Files that arrive before this is set
    /// wait for it.
    var openFilesHandler: (@MainActor ([URL]) -> Void)? {
        didSet {
            let files = waitingFiles
            waitingFiles = []
            openFiles(files)
        }
    }
    private var waitingFiles: [URL] = []

    /// The icon in the menu bar or system tray. Tk allows only one.
    private(set) var trayIcon: TrayIcon?

    private init() throws {
        interpreter = try Interpreter()
    }

    private func configure() {
        // Hide the window that Tk creates at startup.
        interpreter.run("wm", "withdraw", ".")
        // Remove the tear-off entry that Tk adds to menus by default.
        interpreter.run("option", "add", "*tearOff", 0)
        let report = callbacks.add { arguments in
            Diagnostics.report(arguments.first ?? "unknown background error")
            return false
        }
        interpreter.run("interp", "bgerror", "", TclValue.words(callbackCommand, report))
        // Use this theme instead of `default`, which is Tk's default on Linux.
        if windowingSystem == .x11 { interpreter.run("ttk::style", "theme", "use", "clam") }
        if windowingSystem == .aqua {
            // Handles the Quit command, which would otherwise end the process at once.
            let quit = callbacks.add { [weak self] _ in
                self?.requestQuit()
                return false
            }
            interpreter.run("proc", "::tk::mac::Quit", "", TclValue.words(callbackCommand, quit))
            let open = callbacks.add { [weak self] paths in
                self?.openFiles(paths.map { URL(fileURLWithPath: $0) })
                return false
            }
            interpreter.run("proc", "::tk::mac::OpenDocument", "args", "\(callbackCommand) \(open) {*}$args")
        }
        ctk_integrate_main_queue()
    }

    /// Whether the `tk` command has a subcommand. Some need Tk 9.
    func hasTkCommand(_ name: String) -> Bool {
        let map = interpreter.run("namespace", "ensemble", "configure", "tk", "-map").list
        return stride(from: 0, to: map.count, by: 2).contains { map[$0] == name }
    }

    // MARK: The app and the system

    func openFiles(_ files: [URL]) {
        guard !files.isEmpty else { return }
        if let openFilesHandler { openFilesHandler(files) } else { waitingFiles += files }
    }

    /// Tk enables the Settings item while this command exists.
    private func updateSettingsCommand() {
        guard windowingSystem == .aqua else { return }
        let name = "::tk::mac::ShowPreferences"
        if settingsWindow != nil {
            interpreter.run("proc", name, "", TclValue.words(callbackCommand, settingsCallback))
        } else if !interpreter.run("info", "commands", name).string.isEmpty {
            interpreter.run("rename", name, "")
        }
    }

    func setTrayIcon(_ icon: TrayIcon?) {
        guard icon !== trayIcon else { return }
        trayIcon?.remove()
        trayIcon = icon
    }

    // MARK: Windows

    func windowDidOpen(_ window: Window) { openWindows.append(window) }
    func windowDidClose(_ window: Window) { openWindows.removeAll { $0 === window } }

    /// The window to attach dialogs to.
    var frontWindow: Window? {
        let focus = interpreter.run("focus").string
        return openWindows.last { window in
            window.path.map { focus == $0 || focus.hasPrefix($0 + ".") } ?? false
        } ?? openWindows.last
    }

    // MARK: Event loop

    /// Handles events until the last window closes, unless the tray icon keeps
    /// the app running.
    func run() {
        isQuitting = false
        Scheduler.flush()
        while !isQuitting, !openWindows.isEmpty || trayIcon?.keepsAppRunning == true {
            _ = ctk_do_one_event(true)
            Scheduler.flush()
        }
        setTrayIcon(nil)
    }

    /// Runs waiting effects as soon as Tk is idle.
    func flushWhenIdle() {
        guard !isIdleFlushScheduled else { return }
        isIdleFlushScheduled = true
        interpreter.run("after", "idle", TclValue.words(callbackCommand, idleCallback))
    }

    func quit() { isQuitting = true }

    /// Quits, unless a window refuses to close.
    private func requestQuit() {
        for window in openWindows.reversed() where window.isOpen {
            window.show()
            guard window.requestClose() else { return }
        }
        quit()
    }

    /// Handles everything that's pending, without waiting for more.
    func settle() {
        Scheduler.flush()
        while ctk_do_one_event(false) { Scheduler.flush() }
    }
}

let callbackCommand = String(cString: ctk_callback_command)

/// The major version of Tcl: 8 or 9.
let tclMajorVersion = Int(ctk_major_version())

enum WindowingSystem {
    case aqua, x11

    init(_ name: String) { self = name == "aqua" ? .aqua : .x11 }
}
