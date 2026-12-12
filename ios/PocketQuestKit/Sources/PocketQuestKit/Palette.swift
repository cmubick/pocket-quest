/// Deterministic k-means. Seeds are spread through the luminance-sorted pixels.
/// Returns up to `k` colours sorted dark → light.
public func kmeans(_ pixels: [RGB], k: Int, iterations: Int = 12) -> [RGB] {
    guard !pixels.isEmpty else { return defaultPalette }
    let sorted = pixels.sorted { $0.luminance < $1.luminance }
    var centroids = (0..<k).map { i in sorted[min(sorted.count - 1, Int((Double(i) + 0.5) / Double(k) * Double(sorted.count)))] }
    for _ in 0..<iterations {
        var sums = [(Double, Double, Double, Int)](repeating: (0, 0, 0, 0), count: k)
        for p in pixels {
            var best = 0
            var bestD = Double.infinity
            for (j, c) in centroids.enumerated() {
                let d = p.distanceSquared(to: c)
                if d < bestD { bestD = d; best = j }
            }
            sums[best].0 += p.r; sums[best].1 += p.g; sums[best].2 += p.b; sums[best].3 += 1
        }
        centroids = centroids.enumerated().map { j, c in
            let s = sums[j]
            return s.3 > 0 ? RGB((s.0 / Double(s.3)).rounded(), (s.1 / Double(s.3)).rounded(), (s.2 / Double(s.3)).rounded()) : c
        }
    }
    return centroids.sorted { $0.luminance < $1.luminance }
}

public let defaultPalette: [RGB] = [
    RGB(26, 28, 44), RGB(93, 39, 93), RGB(177, 62, 83), RGB(239, 125, 87), RGB(255, 205, 117), RGB(244, 244, 244),
]

/// Phone photos are flatter than pixel art. Pull near-greys to true grey (indoor light makes
/// grey plastic look brown), make real colours bolder, and lift contrast a little.
public func punch(_ c: RGB) -> RGB {
    let l = (c.r + c.g + c.b) / 3
    let k = c.saturation < 0.3 ? 0.25 : 1.3
    func ch(_ v: Double) -> Double { clamp(l + (v - l) * k + (l - 128) * 0.2) }
    return RGB(ch(c.r), ch(c.g), ch(c.b))
}

func nearest(_ p: RGB, in palette: [RGB]) -> RGB {
    var best = palette[0]
    var bd = Double.infinity
    for c in palette {
        let d = p.distanceSquared(to: c)
        if d < bd { bd = d; best = c }
    }
    return best
}
