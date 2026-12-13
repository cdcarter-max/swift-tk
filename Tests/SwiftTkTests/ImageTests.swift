import Testing

@testable import SwiftTk

@MainActor
@Suite(.serialized)
struct ImageTests {
    /// Red, green, and blue above black, white, and gray.
    private func makeImage() -> Image {
        startTk
        let colors: [[Color]] = [
            [Color(hex: 0xFF0000), Color(hex: 0x00FF00), Color(hex: 0x0000FF)],
            [.black, .white, Color(hex: 0x808080)],
        ]
        return Image(width: 3, height: 2) { x, y in colors[y][x] }
    }

    @Test func imagesResizeByWholeNumbers() {
        let image = makeImage()
        let large = image.enlarged(by: 3)
        #expect(large.size == CGSize(width: 9, height: 6))
        #expect(large.pixel(x: 5, y: 2) == Color(hex: 0x00FF00))
        let small = large.reduced(by: 3)
        #expect(small.size == image.size)
        #expect(small.pixel(x: 2, y: 1) == Color(hex: 0x808080))
        #expect(image.size == CGSize(width: 3, height: 2), "the original doesn't change")
    }

    @Test func imagesCrop() {
        let part = makeImage().cropped(to: CGRect(x: 1, y: 0, width: 10, height: 1))
        #expect(part.size == CGSize(width: 2, height: 1))
        #expect(part.pixel(x: 1, y: 0) == Color(hex: 0x0000FF))
    }

    @Test(arguments: [Image.Format.png, .gif])
    func imagesAreEncoded(_ format: Image.Format) throws {
        let data = try makeImage().data(as: format)
        #expect(data.starts(with: format == .png ? [0x89, 0x50, 0x4E, 0x47] : Array("GIF8".utf8)))
        let copy = try Image(data: data)
        #expect(copy.size == CGSize(width: 3, height: 2))
        #expect(copy.pixel(x: 0, y: 0) == Color(hex: 0xFF0000))
    }

    @Test func transparencyIsKept() throws {
        let image = makeImage()
        Runtime.shared.interpreter.run(image, "transparency", "set", 1, 1, true)
        #expect(image.pixel(x: 1, y: 1) == nil)
        #expect(image.enlarged(by: 2).pixel(x: 3, y: 3) == nil)
        #expect(try Image(data: image.data()).pixel(x: 1, y: 1) == nil)
    }

    @Test func imagesAreSaved() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = makeImage()
        let file = folder.appendingPathComponent("a [b] $c.GIF")
        try image.save(to: file)
        #expect(try Data(contentsOf: file).starts(with: Array("GIF8".utf8)))
        #expect(try Image(contentsOf: file).size == image.size)
        #expect(throws: TkError.self) { try image.save(to: folder.appendingPathComponent("a.jpg")) }
        #expect(throws: TkError.self) { try image.save(to: folder.appendingPathComponent("no/a.png")) }
        let colorful = Image(width: 20, height: 20) { x, y in Color(hex: UInt32(x * 20 + y) * 601) }
        #expect(throws: TkError.self) { try colorful.data(as: .gif) }
    }

    @Test func pixelsCanBeTransparent() {
        startTk
        let image = Image(width: 2, height: 1) { x, _ in x == 0 ? .red : nil }
        #expect(image.pixel(x: 0, y: 0) == .red)
        #expect(image.pixel(x: 1, y: 0) == nil)
    }
}
