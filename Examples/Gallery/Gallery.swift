import SwiftTk

/// Demonstrates most of the controls in SwiftTk.
@main
struct Gallery: App {
    var body: Window {
        Window("SwiftTk Gallery", width: 740, height: 560) {
            TabView {
                Tab("Controls") { ControlsDemo() }
                Tab("Form") { FormDemo() }
                Tab("Table") { TableDemo() }
                Tab("Outline") { OutlineDemo() }
                Tab("Canvas") { CanvasDemo() }
                Tab("Styles") { StyleDemo() }
                Tab("Rich Text") { RichTextDemo() }
                Tab("Async") { AsyncDemo() }
            }
        }
    }
}
