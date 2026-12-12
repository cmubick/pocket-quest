/// Turns a photo and its cut-out toys into game art (spec/art-pipeline.md).
public let tileSize = 32

public enum SpriteName: String, CaseIterable, Sendable {
    case hero, enemy, item, goal, floor, wall
}

public typealias SpriteSheet = [SpriteName: RGBAImage]

/// The toy's pixels, sampled on a grid so palettes stay fast on big photos (about `limit` pixels at most).
public func toyPixels(_ photo: RGBAImage, _ toy: ToyCutout, limit: Int = 12_000) -> [RGB] {
    let step = max(1, Int(Double(toy.width * toy.height / limit).squareRoot().rounded(.up)))
    var out = [RGB]()
    for y in stride(from: 0, to: toy.height, by: step) {
        for x in stride(from: 0, to: toy.width, by: step) where toy.mask[y * toy.width + x] {
            out.append(photo.color(x: x + toy.x, y: y + toy.y))
        }
    }
    return out
}

/// Shrink one cut-out toy to a tileSize sprite: average only toy pixels, snap to its own palette, outline it.
public func toySprite(photo: RGBAImage, toy fullToy: ToyCutout, mirrored: Bool = false) -> RGBAImage {
    // Drop the outermost ~1% of the toy (at least 1px), where background bleeds into the mask.
    let toy = fullToy.eroded(by: max(1, max(fullToy.width, fullToy.height) / 100))
    let pad = 1
    let inner = tileSize - pad * 2
    let scale = Double(inner) / Double(max(toy.width, toy.height))
    let sw = max(1, Int((Double(toy.width) * scale).rounded()))
    let sh = max(1, Int((Double(toy.height) * scale).rounded()))
    let ox = pad + (inner - sw) / 2
    let oy = pad + (inner - sh) // stand on the bottom edge
    let palette = kmeans(toyPixels(photo, toy).map(punch), k: 10)
    let outline = palette[0].shaded(0.45)
    var out = RGBAImage(width: tileSize, height: tileSize)

    for y in 0..<sh {
        for x in 0..<sw {
            let x0 = Int(Double(x) / scale), x1 = max(x0 + 1, Int(Double(x + 1) / scale))
            let y0 = Int(Double(y) / scale), y1 = max(y0 + 1, Int(Double(y + 1) / scale))
            var r = 0.0, g = 0.0, b = 0.0
            var n = 0, total = 0
            for yy in y0..<min(y1, toy.height) {
                for xx in x0..<min(x1, toy.width) {
                    total += 1
                    guard toy.mask[yy * toy.width + xx] else { continue }
                    let c = photo.color(x: xx + toy.x, y: yy + toy.y)
                    r += c.r; g += c.g; b += c.b
                    n += 1
                }
            }
            guard total > 0, Double(n) / Double(total) >= 0.35 else { continue }
            let col = nearest(punch(RGB(r / Double(n), g / Double(n), b / Double(n))), in: palette)
            let px = ox + x
            out.set(x: mirrored ? tileSize - 1 - px : px, y: oy + y, col)
        }
    }

    // 1px outline around the silhouette.
    func solid(_ x: Int, _ y: Int) -> Bool {
        x >= 0 && y >= 0 && x < tileSize && y < tileSize && out.alpha(x: x, y: y) > 0
    }
    var edge = [(Int, Int)]()
    for y in 0..<tileSize {
        for x in 0..<tileSize where !solid(x, y) && (solid(x - 1, y) || solid(x + 1, y) || solid(x, y - 1) || solid(x, y + 1)) {
            edge.append((x, y))
        }
    }
    for (x, y) in edge { out.set(x: x, y: y, outline) }
    return out
}

/// Pixels of the photo that belong to no toy, sampled on a grid so it stays fast on big photos.
public func backgroundPixels(_ photo: RGBAImage, toys: [ToyCutout], step: Int = 4) -> [RGB] {
    var out = [RGB]()
    for y in stride(from: 0, to: photo.height, by: step) {
        for x in stride(from: 0, to: photo.width, by: step) where !toys.contains(where: { $0.contains(photoX: x, photoY: y) }) {
            out.append(photo.color(x: x, y: y))
        }
    }
    return out
}

/// A tile textured from a horizontal strip of the photo (fractions of its height), snapped to `palette`.
func stripTexture(_ photo: RGBAImage, from y0f: Double, to y1f: Double, palette: [RGB], seed: Int) -> RGBAImage {
    var out = RGBAImage(width: tileSize, height: tileSize)
    let y0 = Int(Double(photo.height) * y0f), y1 = max(y0 + 1, Int(Double(photo.height) * y1f))
    let bandW = min(photo.width, (y1 - y0) * 2)
    let sx = (seed * 37) % max(1, photo.width - bandW)
    for y in 0..<tileSize {
        for x in 0..<tileSize {
            let px = min(photo.width - 1, sx + x * bandW / tileSize)
            let py = min(photo.height - 1, y0 + y * (y1 - y0) / tileSize)
            out.set(x: x, y: y, nearest(photo.color(x: px, y: py), in: palette))
        }
    }
    return out
}

/// Chunky brick lines so walls read as solid.
func brickify(_ tile: RGBAImage, mortar: RGB) -> RGBAImage {
    var t = tile
    for y in 0..<tileSize {
        for x in 0..<tileSize {
            let row = y / 8
            if y % 8 == 0 || (x + (row % 2) * 8) % 16 == 0 { t.set(x: x, y: y, mortar) }
        }
    }
    return t
}

/// Colour roles for the item and door templates, taken from the toys.
struct Theme {
    var outline, dark, mid, light, accent, highlight: RGB
}

func theme(photo: RGBAImage, toys: [ToyCutout]) -> Theme {
    let px = toys.flatMap { toyPixels(photo, $0) }
    let pal = kmeans(px.isEmpty ? defaultPalette : px, k: 6).map(punch)
    let accent = pal.max { $0.saturation * $0.luminance < $1.saturation * $1.luminance } ?? pal[3]
    return Theme(outline: pal[0].shaded(0.45), dark: pal[1], mid: pal[3], light: pal[4], accent: accent,
                 highlight: pal[5].mixed(with: RGB(255, 255, 255), 0.4))
}

let templates: [SpriteName: [String]] = [
    .item: [
        "............",
        ".....oo.....",
        "....ohho....",
        "...ohaaho...",
        "..ohaaaaao..",
        ".ohaaaaaaao.",
        ".oaaaaaamao.",
        "..oaaaamao..",
        "...oaamao...",
        "....omao....",
        ".....oo.....",
        "............",
    ],
    .goal: [
        "...oooooo...",
        "..ommmmmmo..",
        ".ommddddmmo.",
        ".omddddddmo.",
        ".omddddddmo.",
        ".omddddddmo.",
        ".omdddddamo.",
        ".omddddddmo.",
        ".omddddddmo.",
        ".omddddddmo.",
        ".ommmmmmmmo.",
        "oooooooooooo",
    ],
]

func renderTemplate(_ rows: [String], _ t: Theme) -> RGBAImage {
    var out = RGBAImage(width: tileSize, height: tileSize)
    let k = tileSize / rows.count
    let off = (tileSize - k * rows.count) / 2
    for (y, row) in rows.enumerated() {
        for (x, ch) in row.enumerated() {
            let c: RGB? = switch ch {
            case "o": t.outline
            case "d": t.dark
            case "m": t.mid
            case "l": t.light
            case "a": t.accent
            case "h": t.highlight
            default: nil
            }
            guard let c else { continue }
            for dy in 0..<k { for dx in 0..<k { out.set(x: off + x * k + dx, y: off + y * k + dy, c) } }
        }
    }
    return out
}

/// All six sprites for a game. `heroIndex` picks the toy the kid plays; the next toy is the baddie
/// (mirrored), or the hero itself mirrored when the photo has only one toy.
public func buildSpriteSheet(photo: RGBAImage, toys: [ToyCutout], heroIndex: Int) -> SpriteSheet {
    precondition(!toys.isEmpty)
    let hero = toys[min(max(0, heroIndex), toys.count - 1)]
    let enemy = toys.indices.first { $0 != heroIndex }.map { toys[$0] } ?? hero
    // Toys and items use colour-corrected pixels; floor and walls keep the photo's own warm tones.
    let balanced = whiteBalanced(photo: photo, toys: toys)
    let t = theme(photo: balanced, toys: toys)
    let bgPal = kmeans(backgroundPixels(photo, toys: toys), k: 5)
    return [
        .hero: toySprite(photo: balanced, toy: hero),
        .enemy: toySprite(photo: balanced, toy: enemy, mirrored: true),
        .item: renderTemplate(templates[.item]!, t),
        .goal: renderTemplate(templates[.goal]!, t),
        .floor: stripTexture(photo, from: 0.82, to: 1, palette: bgPal.map { $0.shaded(0.8) }, seed: 1),
        .wall: brickify(stripTexture(photo, from: 0.02, to: 0.3, palette: bgPal.map { $0.shaded(0.55) }, seed: 3),
                        mortar: bgPal[0].shaded(0.3)),
    ]
}
