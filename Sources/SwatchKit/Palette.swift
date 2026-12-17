import CoreGraphics
import Foundation
import ImageIO

/// One dominant colour and how much of the image it covers.
public struct Swatch: Codable, Sendable, Equatable {
    public var red: Int
    public var green: Int
    public var blue: Int
    /// Share of the image's opaque pixels, 0…1.
    public var share: Double
    public var hex: String

    public init(red: Int, green: Int, blue: Int, share: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        self.share = share
        hex = String(format: "#%02X%02X%02X", red, green, blue)
    }
}

public enum SwatchError: Error, Equatable, CustomStringConvertible {
    case unreadable(String)
    case transparent(String)

    public var description: String {
        switch self {
        case .unreadable(let path): return "can't read an image from \(path)"
        case .transparent(let path): return "\(path) has no opaque pixels"
        }
    }
}

struct Lab {
    var l: Double
    var a: Double
    var b: Double

    func distance(_ o: Lab) -> Double {
        let dl = l - o.l
        let da = a - o.a
        let db = b - o.b
        return (dl * dl + da * da + db * db).squareRoot()
    }
}

struct Pixel {
    var r: UInt8
    var g: UInt8
    var b: UInt8
}

public enum Palette {
    /// The dominant colours of the image at `url`, most common first.
    public static func extract(from url: URL, count: Int = 6) throws -> [Swatch] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw SwatchError.unreadable(url.path) }
        let pixels = sample(image)
        guard !pixels.isEmpty else { throw SwatchError.transparent(url.path) }
        return extract(pixels, count: count)
    }

    /// Draws the image at most `side` pixels across in sRGB and keeps the opaque pixels.
    static func sample(_ image: CGImage, side: Int = 128) -> [Pixel] {
        let scale = min(1, Double(side) / Double(max(image.width, image.height)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        // Sample rather than blend, so edges don't invent colours that aren't in the image.
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return [] }
        let bytes = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        var pixels: [Pixel] = []
        pixels.reserveCapacity(width * height)
        for i in 0..<(width * height) {
            let alpha = Int(bytes[i * 4 + 3])
            if alpha < 128 { continue }
            pixels.append(Pixel(r: unpremultiply(bytes[i * 4], alpha), g: unpremultiply(bytes[i * 4 + 1], alpha), b: unpremultiply(bytes[i * 4 + 2], alpha)))
        }
        return pixels
    }

    static func unpremultiply(_ value: UInt8, _ alpha: Int) -> UInt8 {
        if alpha == 255 { return value }
        return UInt8(min(255, (Int(value) * 255 + alpha / 2) / alpha))
    }

    /// k-means++ in CIE Lab with a fixed seed, so the same image always gives the same palette.
    /// Returns up to `count` swatches, most common first.
    /// Clusters closer than `merge` (ΔE) are joined, so a flat image doesn't come back as six shades of one colour.
    static func extract(_ pixels: [Pixel], count: Int, merge: Double = 10) -> [Swatch] {
        let labs = pixels.map(lab)
        // More clusters than colours asked for, then the most common: asking for fewer colours shouldn't
        // blend neighbours (red and yellow into orange) into colours the image doesn't have.
        let k = min(max(count * 2, 8), 16, labs.count)
        var centers = seed(labs, k: k)
        var assignment = [Int](repeating: 0, count: labs.count)
        for _ in 0..<20 {
            var changed = false
            for (i, point) in labs.enumerated() {
                var best = 0
                var bestDistance = Double.infinity
                for (c, center) in centers.enumerated() {
                    let d = point.distance(center)
                    if d < bestDistance {
                        bestDistance = d
                        best = c
                    }
                }
                if assignment[i] != best {
                    assignment[i] = best
                    changed = true
                }
            }
            centers = means(labs, assignment, previous: centers)
            if !changed { break }
        }

        // Join near-identical clusters, biggest first.
        var groups: [(center: Lab, members: [Int])] = []
        for c in 0..<centers.count {
            let members = assignment.indices.filter { assignment[$0] == c }
            if members.isEmpty { continue }
            groups.append((centers[c], members))
        }
        groups.sort { $0.members.count > $1.members.count }
        var joined: [(center: Lab, members: [Int])] = []
        for group in groups {
            if let i = joined.firstIndex(where: { $0.center.distance(group.center) < merge }) {
                joined[i].members += group.members
            } else {
                joined.append(group)
            }
        }

        let total = Double(pixels.count)
        let swatches = joined.map { group -> Swatch in
            var r = 0
            var g = 0
            var b = 0
            for i in group.members {
                r += Int(pixels[i].r)
                g += Int(pixels[i].g)
                b += Int(pixels[i].b)
            }
            let n = group.members.count
            return Swatch(red: (r + n / 2) / n, green: (g + n / 2) / n, blue: (b + n / 2) / n, share: Double(n) / total)
        }
        // Slivers under 0.5% are edge pixels and noise, not colours anyone would pick.
        let sorted = swatches.sorted { $0.share > $1.share }
        let visible = sorted.filter { $0.share >= 0.005 }
        return Array((visible.isEmpty ? sorted : visible).prefix(count))
    }

    static func seed(_ labs: [Lab], k: Int) -> [Lab] {
        var random = Generator(seed: 0x5EED)
        var centers = [labs[labs.count / 2]]
        var nearest = labs.map { $0.distance(centers[0]) }
        while centers.count < k {
            let weights = nearest.map { $0 * $0 }
            let sum = weights.reduce(0, +)
            if sum == 0 { break }
            var target = Double(random.next() % 1_000_000) / 1_000_000 * sum
            var chosen = labs.count - 1
            for (i, w) in weights.enumerated() {
                target -= w
                if target <= 0 {
                    chosen = i
                    break
                }
            }
            centers.append(labs[chosen])
            for i in labs.indices { nearest[i] = min(nearest[i], labs[i].distance(labs[chosen])) }
        }
        return centers
    }

    static func means(_ labs: [Lab], _ assignment: [Int], previous: [Lab]) -> [Lab] {
        var sums = [Lab](repeating: Lab(l: 0, a: 0, b: 0), count: previous.count)
        var counts = [Int](repeating: 0, count: previous.count)
        for (i, c) in assignment.enumerated() {
            sums[c].l += labs[i].l
            sums[c].a += labs[i].a
            sums[c].b += labs[i].b
            counts[c] += 1
        }
        return previous.indices.map { c in
            guard counts[c] > 0 else { return previous[c] }
            let n = Double(counts[c])
            return Lab(l: sums[c].l / n, a: sums[c].a / n, b: sums[c].b / n)
        }
    }

    /// sRGB → CIE Lab (D65).
    static func lab(_ p: Pixel) -> Lab {
        func linear(_ c: UInt8) -> Double {
            let v = Double(c) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116.0 }
        let r = linear(p.r)
        let g = linear(p.g)
        let b = linear(p.b)
        let x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
        let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
        let fx = f(x)
        let fy = f(y)
        let fz = f(z)
        return Lab(l: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz))
    }
}

/// A small fixed-seed generator (SplitMix64), so palettes are reproducible.
struct Generator {
    var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
