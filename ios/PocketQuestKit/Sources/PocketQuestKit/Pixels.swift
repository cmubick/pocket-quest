/// An RGB colour with 0–255 channels, kept as Double so averaging doesn't round early.
public struct RGB: Equatable, Sendable {
    public var r: Double, g: Double, b: Double
    public init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    public var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }

    public var saturation: Double {
        let mx = max(r, g, b), mn = min(r, g, b)
        return mx == 0 ? 0 : (mx - mn) / mx
    }

    func distanceSquared(to o: RGB) -> Double {
        (r - o.r) * (r - o.r) + (g - o.g) * (g - o.g) + (b - o.b) * (b - o.b)
    }

    public func shaded(_ f: Double) -> RGB {
        RGB(clamp(r * f), clamp(g * f), clamp(b * f))
    }

    public func mixed(with o: RGB, _ t: Double) -> RGB {
        RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t)
    }
}

@inline(__always) func clamp(_ v: Double) -> Double { min(255, max(0, v.rounded())) }

/// A plain RGBA8 bitmap, row-major, origin top-left. The app converts to and from CGImage.
public struct RGBAImage: Sendable {
    public let width: Int
    public let height: Int
    public var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height * 4)
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    public init(width: Int, height: Int) {
        self.init(width: width, height: height, pixels: [UInt8](repeating: 0, count: width * height * 4))
    }

    public func color(x: Int, y: Int) -> RGB {
        let i = (y * width + x) * 4
        return RGB(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2]))
    }

    public func alpha(x: Int, y: Int) -> UInt8 { pixels[(y * width + x) * 4 + 3] }

    public mutating func set(x: Int, y: Int, _ c: RGB, alpha: UInt8 = 255) {
        let i = (y * width + x) * 4
        pixels[i] = UInt8(clamp(c.r))
        pixels[i + 1] = UInt8(clamp(c.g))
        pixels[i + 2] = UInt8(clamp(c.b))
        pixels[i + 3] = alpha
    }
}

/// One character found in a photo: its bounding box in the photo and a mask the same size (true = character).
public struct Cutout: Sendable {
    public var x: Int, y: Int, width: Int, height: Int
    public var mask: [Bool]

    public init(x: Int, y: Int, width: Int, height: Int, mask: [Bool]) {
        precondition(mask.count == width * height)
        self.x = x; self.y = y; self.width = width; self.height = height
        self.mask = mask
    }

    public var area: Int { mask.reduce(0) { $0 + ($1 ? 1 : 0) } }

    /// The mask shrunk by `radius` pixels. Cut-out edges often carry a sliver of background
    /// (wood flecks on a sprite's rim); trimming them gives cleaner sprites.
    public func eroded(by radius: Int) -> Cutout {
        guard radius > 0 else { return self }
        var m = mask
        for y in 0..<height {
            for x in 0..<width where mask[y * width + x] {
                outer: for dy in -radius...radius {
                    for dx in -radius...radius {
                        let nx = x + dx, ny = y + dy
                        if nx < 0 || ny < 0 || nx >= width || ny >= height || !mask[ny * width + nx] {
                            m[y * width + x] = false
                            break outer
                        }
                    }
                }
            }
        }
        return Cutout(x: x, y: y, width: width, height: height, mask: m)
    }

    public func contains(photoX px: Int, photoY py: Int) -> Bool {
        let lx = px - x, ly = py - y
        guard lx >= 0, ly >= 0, lx < width, ly < height else { return false }
        return mask[ly * width + lx]
    }

    /// Build cut-outs from a full-photo mask per character (as Vision returns them): crop each to its bounding box.
    public static func fromFullMask(_ full: [Bool], photoWidth w: Int, photoHeight h: Int) -> Cutout? {
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h {
            for x in 0..<w where full[y * w + x] {
                x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y)
            }
        }
        guard x1 >= x0, y1 >= y0 else { return nil }
        let bw = x1 - x0 + 1, bh = y1 - y0 + 1
        var m = [Bool](repeating: false, count: bw * bh)
        for y in 0..<bh {
            for x in 0..<bw { m[y * bw + x] = full[(y + y0) * w + x + x0] }
        }
        return Cutout(x: x0, y: y0, width: bw, height: bh, mask: m)
    }
}
