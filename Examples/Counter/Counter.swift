import SwiftTk

@main
struct Counter: App {
    @State var count = 0

    var body: Window {
        Window("Counter") {
            Label("\(count)", font: .largeTitle)
                .set(\.textColor, to: count < 0 ? .red : .text)
            HStack {
                Button("−") { count -= 1 }
                Button("Reset") { count = 0 }
                    .disabled(count == 0)
                Button("+") { count += 1 }
            }
        }
    }
}
