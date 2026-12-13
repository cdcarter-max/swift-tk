import Foundation
import Testing

@testable import SwiftTk

#if canImport(AppKit)
import AppKit
#endif

/// Tests of what the app shares with the system: files, settings, the tray, and
/// notifications. They never post a notification or open a print dialog.
@MainActor
@Suite(.serialized)
struct SystemTests {
    private struct TestApp: App {
        @State var files: [URL] = []
        var body: Window { Window("Main") { Label("\(files.count)") } }
        var settings: Window? { Window("Settings") { Label("x") } }
        func openFiles(_ files: [URL]) { self.files += files }
    }

    private struct PlainApp: App {
        var body: Window { Window("Plain") { Label("x") } }
    }

    private func reset() {
        for window in Runtime.shared.openWindows { window.close() }
        Runtime.shared.settingsWindow = nil
        Runtime.shared.openFilesHandler = nil
        settle()
    }

    /// Files can arrive before the app is ready for them.
    @Test func filesWaitForTheApp() {
        startTk
        defer { reset() }
        let first = URL(fileURLWithPath: "/tmp/with [brackets] $and spaces")
        let second = URL(fileURLWithPath: "/tmp/second")
        if Runtime.shared.windowingSystem == .aqua {
            Runtime.shared.interpreter.run("::tk::mac::OpenDocument", first.path, second.path)
        } else {
            Runtime.shared.openFiles([first, second])
        }
        let app = TestApp()
        app.launch()
        #expect(app.files.map(\.path) == [first.path, second.path])
        Runtime.shared.openFiles([second])
        #expect(app.files.count == 3)
    }

    @Test func argumentsCanNameFiles() {
        let url = URL(fileURLWithPath: #filePath)
        #expect(TestApp.files(in: ["-x", url.path, "/no/such/file", url.absoluteString]).map(\.path) == [url.path, url.path])
    }

    @Test func settingsOpenFromTheAppMenu() {
        startTk
        defer { reset() }
        PlainApp().launch()
        PlainApp.showSettings()
        #expect(Runtime.shared.openWindows.map(\.title) == ["Plain"])
        #expect(!isSettingsItemEnabled)

        TestApp().launch()
        #if canImport(AppKit)
        #expect(isSettingsItemEnabled)
        Runtime.shared.interpreter.run("::tk::mac::ShowPreferences")
        #else
        TestApp.showSettings()
        #endif
        #expect(Runtime.shared.openWindows.last?.title == "Settings")
        TestApp.showSettings()
        #expect(Runtime.shared.openWindows.filter { $0.title == "Settings" }.count == 1)
    }

    private var isSettingsItemEnabled: Bool {
        #if canImport(AppKit)
        settle()
        let menu = NSApp.mainMenu?.items.first?.submenu
        menu?.update()
        return menu?.items.first { $0.keyEquivalent == "," }?.isEnabled ?? false
        #else
        return false
        #endif
    }

    @Test func tk9FeaturesAreDetected() {
        startTk
        let isTk9 = tclMajorVersion >= 9
        #expect(TrayIcon.isAvailable == isTk9)
        #expect(SystemNotification.isAvailable == isTk9)
        #expect(Dialog.canPrint == isTk9)
        if !isTk9 { #expect(!SystemNotification.post("x")) }
        // The canvas isn't on screen, so this can't open a dialog.
        #expect(throws: TkError.self) { try Dialog.print(Canvas()) }
    }

    @Test func trayIconsFollowState() {
        startTk
        @State var tip = "100% [exit]"
        var clicks = 0
        let image = Image(width: 18, height: 18) { _, _ in .red }
        let icon = TrayIcon(image, tooltip: tip, onClick: { clicks += 1 }) { MenuItem("Quit") {} }
        let other = TrayIcon(image)
        let tk = Runtime.shared.interpreter
        var problems: [String] = []
        let previous = Diagnostics.handler
        Diagnostics.handler = { problems.append($0) }
        defer {
            Diagnostics.handler = previous
            #expect(problems == [])
        }
        icon.show()
        #expect(icon.isShown == TrayIcon.isAvailable)
        guard TrayIcon.isAvailable else { return }
        @MainActor func current(_ option: String) -> TclResult { tk.run("tk", "systray", "configure", option) }
        if Runtime.shared.windowingSystem == .aqua { #expect(current("-text").string == tip) }
        tip = "new"
        settle()
        #expect(current("-text").string == "new")
        tk.run(words: current("-button1").list)
        #expect(clicks == 1)
        let menu = icon.makeMenu()
        #expect(menu.map { tk.run($0.path, "entrycget", 0, "-label").string } == "Quit")

        other.show()
        #expect(!icon.isShown && other.isShown)
        #expect(other.makeMenu() == nil)
        icon.hide()
        #expect(tk.run("tk", "systray", "exists").bool, "hiding the old icon leaves the new one")
        other.hide()
        #expect(!tk.run("tk", "systray", "exists").bool)
    }

    /// A tray icon can keep the app running, and goes away when the app quits.
    @Test func trayIconsCanKeepTheAppRunning() {
        startTk
        guard TrayIcon.isAvailable else { return }
        let icon = TrayIcon(Image(width: 18, height: 18) { _, _ in .blue })
        icon.keepsAppRunning = true
        icon.show()
        var ticks = 0
        let timer = CallbackBag()
        Ticker(interval: .milliseconds(10)) {
            ticks += 1
            if ticks == 3 { Runtime.shared.quit() }
        }.start(with: timer)
        Runtime.shared.run()
        timer.removeAll()
        #expect(ticks == 3)
        #expect(!icon.isShown)
    }

    @Test func notificationsCantRunScripts() {
        let text = SystemNotification.withoutScriptSyntax(#"a" & (do shell script "x") & "\"#)
        #expect(!text.contains("\"") && !text.contains("\\"))
        #expect(SystemNotification.withoutScriptSyntax(#"say "hi""#) == "say “hi”")
        #if canImport(AppKit)
        // Compiles the script as Tk writes it, without running it.
        let script = NSAppleScript(source: "display notification \"\(text)\" with title \"\(text)\"")
        #expect(script?.compileAndReturnError(nil) == true)
        #endif
    }
}
