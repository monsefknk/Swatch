import Foundation

/// Ways to paste a palette into a project.
public enum Formats {
    /// CSS custom properties.
    public static func css(_ swatches: [Swatch]) -> String {
        var lines = [":root {"]
        for (i, s) in swatches.enumerated() { lines.append("  --swatch-\(i + 1): \(s.hex.lowercased());") }
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    /// A SwiftUI `Color` extension.
    public static func swift(_ swatches: [Swatch]) -> String {
        var lines = ["import SwiftUI", "", "extension Color {"]
        for (i, s) in swatches.enumerated() {
            let r = String(format: "%.3f", Double(s.red) / 255)
            let g = String(format: "%.3f", Double(s.green) / 255)
            let b = String(format: "%.3f", Double(s.blue) / 255)
            lines.append("    static let swatch\(i + 1) = Color(red: \(r), green: \(g), blue: \(b)) // \(s.hex)")
        }
        lines.append("}")
        return lines.joined(separator: "\n")
    }
}
