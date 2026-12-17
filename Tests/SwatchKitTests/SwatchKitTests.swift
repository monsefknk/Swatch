import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import SwatchKit

/// Writes a 100-pixel-tall PNG of vertical stripes, then `clear` transparent columns.
func stripes(_ parts: [(rgb: (Int, Int, Int), width: Int)], clear: Int = 0) throws -> URL {
    let width = parts.reduce(clear) { $0 + $1.width }
    let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try XCTUnwrap(CGContext(data: nil, width: width, height: 100, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    var x = 0
    for part in parts {
        let (r, g, b) = part.rgb
        context.setFillColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        context.fill(CGRect(x: x, y: 0, width: part.width, height: 100))
        x += part.width
    }
    context.clear(CGRect(x: x, y: 0, width: clear, height: 100))
    let image = try XCTUnwrap(context.makeImage())
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("swatch-\(UUID().uuidString).png")
    let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    return url
}

final class PaletteTests: XCTestCase {
    func testFindsColoursAndShares() throws {
        let url = try stripes([((217, 74, 56), 150), ((31, 58, 95), 90), ((244, 235, 217), 60)])
        defer { try? FileManager.default.removeItem(at: url) }
        let swatches = try Palette.extract(from: url)
        XCTAssertEqual(swatches.map(\.hex), ["#D94A38", "#1F3A5F", "#F4EBD9"])
        XCTAssertEqual(swatches[0].share, 0.5, accuracy: 0.02)
        XCTAssertEqual(swatches[1].share, 0.3, accuracy: 0.02)
        XCTAssertEqual(swatches[2].share, 0.2, accuracy: 0.02)
    }

    func testOneColourIsOneSwatch() throws {
        let url = try stripes([((40, 160, 90), 64)])
        defer { try? FileManager.default.removeItem(at: url) }
        let swatches = try Palette.extract(from: url, count: 6)
        XCTAssertEqual(swatches, [Swatch(red: 40, green: 160, blue: 90, share: 1)])
    }

    func testIgnoresTransparentPixels() throws {
        let url = try stripes([((40, 160, 90), 50)], clear: 50)
        defer { try? FileManager.default.removeItem(at: url) }
        let swatches = try Palette.extract(from: url)
        XCTAssertEqual(swatches.map(\.hex), ["#28A05A"])
        XCTAssertEqual(swatches[0].share, 1)
    }

    func testCountKeepsTheLargest() throws {
        let colours = [(255, 0, 0), (0, 160, 0), (0, 0, 255), (250, 220, 0), (120, 0, 160)]
        let url = try stripes(zip(colours, [100, 80, 60, 40, 20]).map { ($0, $1) })
        defer { try? FileManager.default.removeItem(at: url) }
        let swatches = try Palette.extract(from: url, count: 3)
        XCTAssertEqual(swatches.map(\.hex), ["#FF0000", "#00A000", "#0000FF"])
    }

    func testDropsSlivers() throws {
        let url = try stripes([((10, 10, 10), 999), ((250, 250, 250), 1)])
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try Palette.extract(from: url).map(\.hex), ["#0A0A0A"])
    }

    func testSameImageSamePalette() throws {
        let url = try stripes([((200, 120, 40), 30), ((20, 90, 140), 50), ((240, 240, 240), 20), ((90, 30, 60), 25)])
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try Palette.extract(from: url), try Palette.extract(from: url))
    }

    func testErrors() throws {
        let clear = try stripes([], clear: 20)
        defer { try? FileManager.default.removeItem(at: clear) }
        XCTAssertThrowsError(try Palette.extract(from: clear)) { XCTAssertEqual($0 as? SwatchError, .transparent(clear.path)) }
        let text = FileManager.default.temporaryDirectory.appendingPathComponent("swatch-\(UUID().uuidString).txt")
        try Data("not an image".utf8).write(to: text)
        defer { try? FileManager.default.removeItem(at: text) }
        XCTAssertThrowsError(try Palette.extract(from: text)) { XCTAssertEqual($0 as? SwatchError, .unreadable(text.path)) }
    }

    func testLab() {
        let white = Palette.lab(Pixel(r: 255, g: 255, b: 255))
        XCTAssertEqual(white.l, 100, accuracy: 0.01)
        XCTAssertEqual(white.a, 0, accuracy: 0.01)
        let red = Palette.lab(Pixel(r: 255, g: 0, b: 0))
        XCTAssertEqual(red.l, 53.24, accuracy: 0.05)
        XCTAssertEqual(red.a, 80.09, accuracy: 0.1)
        XCTAssertEqual(red.b, 67.20, accuracy: 0.1)
    }
}

final class FormatTests: XCTestCase {
    let swatches = [Swatch(red: 217, green: 74, blue: 56, share: 0.5), Swatch(red: 31, green: 58, blue: 95, share: 0.5)]

    func testCSS() {
        XCTAssertEqual(Formats.css(swatches), ":root {\n  --swatch-1: #d94a38;\n  --swatch-2: #1f3a5f;\n}")
    }

    func testSwift() {
        let text = Formats.swift(swatches)
        XCTAssertTrue(text.contains("static let swatch1 = Color(red: 0.851, green: 0.290, blue: 0.220) // #D94A38"), text)
        XCTAssertTrue(text.hasPrefix("import SwiftUI"))
    }
}
