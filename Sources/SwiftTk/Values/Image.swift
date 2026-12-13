import Foundation

/// A picture to show in a label, button, or canvas.
///
/// PNG and GIF always work. SVG needs Tk 9.
@MainActor
public final class Image {
    private static var counter = 0
    private let name: String

    private init(options: [any TclRepresentable]) throws(TkError) {
        Image.counter += 1
        let name = "swifttk_image\(Image.counter)"
        do {
            let words: [any TclRepresentable] = ["image", "create", "photo", name] + options
            try Runtime.shared.interpreter.attempt(words: words)
        } catch {
            throw .invalidImage(error.reason)
        }
        // Set `name` last. `deinit` deletes the image, and it runs only if all
        // properties are initialized.
        self.name = name
    }

    /// Loads an image file.
    ///
    /// - Throws: ``TkError/invalidImage(_:)`` if the file is missing or isn't
    ///   a supported image.
    public convenience init(contentsOf url: URL) throws(TkError) {
        try self.init(options: ["-file", url.path])
    }

    /// Creates an image from the contents of an image file.
    ///
    /// - Throws: ``TkError/invalidImage(_:)`` if the data isn't a supported
    ///   image.
    public convenience init(data: Data) throws(TkError) {
        try self.init(options: ["-data", data.base64EncodedString()])
    }

    /// Creates an image by choosing the color of every pixel.
    ///
    /// This one fades from black to white:
    ///
    /// ```swift
    /// let gradient = Image(width: 100, height: 20) { x, _ in
    ///     Color(white: Double(x) / 99)
    /// }
    /// ```
    ///
    /// Pixel (0, 0) is at the top left. The width and height must be at least
    /// 1.
    public convenience init(width: Int, height: Int, pixel: (_ x: Int, _ y: Int) -> Color) {
        precondition(width > 0 && height > 0, "An image needs a positive size")
        do {
            try self.init(options: ["-width", width, "-height", height])
        } catch {
            fatalError("SwiftTk: \(error)")
        }
        let rows = (0..<height).map { y in (0..<width).map { x in pixel(x, y) } }
        Runtime.shared.interpreter.run(name, "put", rows)
    }

    deinit {
        Task { @MainActor [name] in
            Runtime.shared.interpreter.run("image", "delete", name)
        }
    }

    /// The size in pixels.
    public var size: CGSize {
        let interpreter = Runtime.shared.interpreter
        return CGSize(
            width: interpreter.run("image", "width", name).double,
            height: interpreter.run("image", "height", name).double
        )
    }
}

extension Image: TclRepresentable {
    var tclValue: TclValue { .string(name) }
}

/// An image option. Holding on to it keeps the image alive while it's shown.
struct ImageOption: TclRepresentable {
    let image: Image?
    var tclValue: TclValue { image?.tclValue ?? .string("") }
}
