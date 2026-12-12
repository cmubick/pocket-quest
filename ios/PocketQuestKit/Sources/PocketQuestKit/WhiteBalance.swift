/// Indoor light and a wooden table tint everything warm, so grey plastic photographs as tan.
/// We estimate the tint from the characters' least colourful pixels (most characters have some grey,
/// white or black parts) and remove it. A character that is colourful all over is left alone.
public struct WhiteBalance: Equatable, Sendable {
    public var r: Double, g: Double, b: Double
    public static let identity = WhiteBalance(r: 1, g: 1, b: 1)

    public func apply(_ c: RGB) -> RGB { RGB(clamp(c.r * r), clamp(c.g * g), clamp(c.b * b)) }

    public static func estimate(photo: RGBAImage, characters: [Cutout]) -> WhiteBalance {
        let px = characters.flatMap { characterPixels(photo, $0) }.filter { $0.luminance > 40 && $0.luminance < 245 }
        guard px.count >= 50 else { return .identity }
        // The least saturated third are our grey candidates.
        let candidates = px.sorted { $0.saturation < $1.saturation }.prefix(max(1, px.count / 3))
        let n = Double(candidates.count)
        let avg = RGB(candidates.reduce(0) { $0 + $1.r } / n,
                      candidates.reduce(0) { $0 + $1.g } / n,
                      candidates.reduce(0) { $0 + $1.b } / n)
        // If even these are strongly coloured, the character has no greys: don't touch it.
        guard avg.saturation < 0.45, avg.r > 0, avg.g > 0, avg.b > 0 else { return .identity }
        let m = (avg.r + avg.g + avg.b) / 3
        func gain(_ v: Double) -> Double { min(1.6, max(0.6, m / v)) }
        return WhiteBalance(r: gain(avg.r), g: gain(avg.g), b: gain(avg.b))
    }
}

/// A copy of the photo with the characters' colour cast removed (used for character sprites and item colours).
public func whiteBalanced(photo: RGBAImage, characters: [Cutout]) -> RGBAImage {
    let wb = WhiteBalance.estimate(photo: photo, characters: characters)
    guard wb != .identity else { return photo }
    var out = photo
    for y in 0..<photo.height {
        for x in 0..<photo.width {
            out.set(x: x, y: y, wb.apply(photo.color(x: x, y: y)), alpha: photo.alpha(x: x, y: y))
        }
    }
    return out
}
