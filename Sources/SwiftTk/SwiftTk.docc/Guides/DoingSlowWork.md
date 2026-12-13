# Doing Slow Work

Use tasks to keep the app from freezing.

## Start a task

The app can't respond while your code is busy. If something takes a while, do it in a `Task`:

```swift
@State var status = "Ready"
@State var isLoading = false

Button("Load") {
    isLoading = true
    Task {
        defer { isLoading = false }
        do {
            let count = try await countWords(in: url)
            status = "\(count) words"
        } catch {
            status = "Couldn't read the file: \(error.localizedDescription)"
        }
    }
}
.disabled(isLoading)
```

You can change state directly from the task.

`await` alone doesn't move work to the background. Mark slow functions of your own with `@concurrent`, or they will still freeze the app:

```swift
@concurrent
func countWords(in url: URL) async throws -> Int {
    try String(contentsOf: url, encoding: .utf8).split(separator: " ").count
}
```

## Repeat something

Use ``Modifiable/every(_:perform:)`` for clocks and animations. It runs only while the widget is on screen.

```swift
Label(now.formatted(date: .omitted, time: .standard))
    .every(.seconds(1)) { now = Date() }
```

## Watch out for

- **Dialogs:** `@MainActor` tasks wait until an open ``Dialog`` closes. Repeating actions and updates keep going.
- **Async main functions:** If you call ``App/main()`` yourself instead of using `@main`, don't call it from an `async` function. Your `@MainActor` tasks would never run.
