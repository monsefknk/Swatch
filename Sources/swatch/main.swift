import Foundation
import SwatchKit

enum SwatchCLI { static let version = "0.1.0" }

let usage = """
swatch \(SwatchCLI.version) · the dominant colours of any image

USAGE
  swatch IMAGE              Up to 6 colours, most common first, with terminal swatches
  swatch IMAGE --count N    Up to N colours (1 to 12)
  swatch IMAGE --css        CSS custom properties
  swatch IMAGE --swift      A SwiftUI Color extension
  swatch IMAGE --json       Hex, RGB and share as JSON

OPTIONS
  --no-color, --version

Reads anything ImageIO opens: PNG, JPEG, HEIC, TIFF, GIF, WebP and more. Transparent pixels are ignored.
"""

var rest = Array(CommandLine.arguments.dropFirst())
var count = 6
if let i = rest.firstIndex(of: "--count") {
    guard i + 1 < rest.count, let n = Int(rest[i + 1]), (1...12).contains(n) else {
        Terminal.fail("--count needs a number from 1 to 12")
        exit(2)
    }
    count = n
    rest.removeSubrange(i...(i + 1))
}
let flags = Set(rest.filter { $0.hasPrefix("-") })
let paths = rest.filter { !$0.hasPrefix("-") }
let known: Set = ["--css", "--swift", "--json", "--no-color", "--version", "-v", "--help", "-h"]
if let unknown = flags.subtracting(known).first {
    Terminal.fail("unknown option \(unknown). Run 'swatch --help' for the options.")
    exit(2)
}
if flags.contains("--version") || flags.contains("-v") {
    Terminal.say("swatch \(SwatchCLI.version)")
    exit(0)
}
if flags.contains("--help") || flags.contains("-h") || paths.isEmpty {
    Terminal.say(usage)
    exit(paths.isEmpty && !(flags.contains("--help") || flags.contains("-h")) ? 2 : 0)
}
guard paths.count == 1 else {
    Terminal.fail("one image at a time, please")
    exit(2)
}

let path = paths[0]
let swatches: [Swatch]
do {
    guard FileManager.default.fileExists(atPath: path) else { throw SwatchError.unreadable(path) }
    swatches = try Palette.extract(from: URL(fileURLWithPath: path), count: count)
} catch {
    Terminal.fail("\(error)")
    exit(2)
}

if flags.contains("--json") {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    if let data = try? encoder.encode(swatches) { Terminal.say(String(decoding: data, as: UTF8.self)) }
} else if flags.contains("--css") {
    Terminal.say(Formats.css(swatches))
} else if flags.contains("--swift") {
    Terminal.say(Formats.swift(swatches))
} else {
    let color = Terminal.colorEnabled(disabled: flags.contains("--no-color"))
    let name = (path as NSString).lastPathComponent
    Terminal.say("\(name) · \(swatches.count) colour\(swatches.count == 1 ? "" : "s")")
    for s in swatches {
        let percent = String(format: "%3.0f%%", s.share * 100)
        let block = color ? "\u{1B}[38;2;\(s.red);\(s.green);\(s.blue)m██████\u{1B}[0m  " : ""
        Terminal.say("  " + block + s.hex + "  " + percent + "   rgb(\(s.red), \(s.green), \(s.blue))")
    }
}
