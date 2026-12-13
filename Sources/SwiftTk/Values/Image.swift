import Foundation

/// A picture to show in a label, button, or canvas.
///
/// PNG and GIF always work. SVG needs Tk 9.
@MainActor
public final class Image {
    private static var counter = 0
    private let name: String

    /// A file format for saving images.
    public enum Format: String, Sendable {
        /// PNG, which keeps every color.
        case png
        /// GIF, which holds at most 256 colors.
        case gif
    }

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
    /// Pixel (0, 0) is at the top left. Return `nil` for a transparent pixel.
    /// The width and height must be at least 1.
    public convenience init(width: Int, height: Int, pixel: (_ x: Int, _ y: Int) -> Color?) {
        precondition(width > 0 && height > 0, "An image needs a positive size")
        do {
            try self.init(options: ["-width", width, "-height", height])
        } catch {
            fatalError("SwiftTk: \(error)")
        }
        var transparent: [(x: Int, y: Int)] = []
        let rows = (0..<height).map { y in
            (0..<width).map { x in
                if let color = pixel(x, y) { return color }
                transparent.append((x, y))
                return .black
            }
        }
        let interpreter = Runtime.shared.interpreter
        interpreter.run(name, "put", rows)
        for (x, y) in transparent { interpreter.run(name, "transparency", "set", x, y, true) }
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

    /// Returns the color of a pixel, or `nil` if it's fully transparent.
    ///
    /// Pixel (0, 0) is at the top left. The pixel must be inside the image.
    public func pixel(x: Int, y: Int) -> Color? {
        let size = size
        precondition(
            x >= 0 && y >= 0 && x < Int(size.width) && y < Int(size.height), "The pixel is outside the image")
        let interpreter = Runtime.shared.interpreter
        if interpreter.run(name, "transparency", "get", x, y).bool { return nil }
        let channels = interpreter.run(name, "get", x, y).doubles
        guard channels.count >= 3 else { return nil }
        return Color(red: channels[0] / 255, green: channels[1] / 255, blue: channels[2] / 255)
    }

    // MARK: Resizing and cropping

    /// Returns a copy that's a whole number of times larger.
    ///
    /// ```swift
    /// let doubled = icon.enlarged(by: 2)
    /// ```
    public func enlarged(by factor: Int) -> Image {
        precondition(factor > 0, "An image can only grow by 1 or more")
        return copy(["-zoom", factor])
    }

    /// Returns a copy that's a whole number of times smaller.
    ///
    /// This keeps one pixel out of every `factor` in each direction, so fine
    /// detail can get lost.
    public func reduced(by factor: Int) -> Image {
        precondition(factor > 0, "An image can only shrink by 1 or more")
        return copy(["-subsample", factor])
    }

    /// Returns a copy of part of the image.
    ///
    /// The rectangle is in pixels from the top left corner. It must overlap
    /// the image, and anything outside is left out.
    public func cropped(to rectangle: CGRect) -> Image {
        let part = rectangle.integral.intersection(CGRect(origin: .zero, size: size))
        precondition(!part.isEmpty, "The rectangle is outside the image")
        return copy(["-from", Int(part.minX), Int(part.minY), Int(part.maxX), Int(part.maxY)])
    }

    private func copy(_ options: [any TclRepresentable]) -> Image {
        do {
            let image = try Image(options: [])
            Runtime.shared.interpreter.run(words: [image.name, "copy", name] + options)
            return image
        } catch {
            fatalError("SwiftTk: \(error)")
        }
    }

    // MARK: Saving

    /// Returns the contents of an image file.
    ///
    /// - Throws: ``TkError/cannotSaveImage(_:)`` if the image has too many
    ///   colors for the format.
    public func data(as format: Format = .png) throws(TkError) -> Data {
        // Encode the bytes as text inside Tcl, because results arrive as strings.
        let script = "binary encode base64 [\(name) data -format \(format.rawValue)]"
        let text: String
        do {
            text = try Runtime.shared.interpreter.attempt("eval", script).string
        } catch {
            throw .cannotSaveImage(error.reason)
        }
        guard let data = Data(base64Encoded: text) else { throw .cannotSaveImage("Tk returned invalid data") }
        return data
    }

    /// Saves the image to a file, replacing any that's there.
    ///
    /// The format comes from the file name, which should end in `.png` or
    /// `.gif`. For other names, pass a format.
    ///
    /// - Throws: ``TkError/cannotSaveImage(_:)`` if the file can't be written
    ///   or the format doesn't suit the image.
    public func save(to url: URL, as format: Format? = nil) throws(TkError) {
        guard let format = format ?? Format(rawValue: url.pathExtension.lowercased()) else {
            throw .cannotSaveImage("“\(url.lastPathComponent)” doesn't end in .png or .gif")
        }
        let data = try data(as: format)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw .cannotSaveImage(error.localizedDescription)
        }
    }
}

extension Image: TclRepresentable {
    public var tclValue: TclValue { .string(name) }
}

/// An image option. Holding on to it keeps the image alive while it's shown.
struct ImageOption: TclRepresentable {
    let image: Image?
    var tclValue: TclValue { image?.tclValue ?? .string("") }
}
