import SwiftTk

/// Performs a long operation in a task.
struct AsyncDemo: Component {
    @State var progress = 0.0
    @State var status = "Ready"
    @State var work: Task<Void, Never>?

    var body: Widget {
        VStack(alignment: .leading) {
            Label(status)
            ProgressBar(value: progress)
            HStack {
                Button("Start", action: start).disabled(work != nil)
                Button("Cancel") { work?.cancel() }.enabled(work != nil)
            }
        }
    }

    func start() {
        work = Task {
            defer { work = nil }
            do {
                for step in 1...20 {
                    status = "Working on step \(step) of 20…"
                    try await Task.sleep(for: .milliseconds(150))
                    progress = Double(step) / 20
                }
                status = "Finished"
            } catch {
                status = "Canceled"
                progress = 0
            }
        }
    }
}
