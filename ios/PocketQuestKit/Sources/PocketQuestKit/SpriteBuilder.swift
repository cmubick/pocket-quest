/// Turns a photo and its cut-out characters into game art (spec/art-pipeline.md).
public let tileSize = 64

public enum SpriteName: String, CaseIterable, Sendable {
    case hero, enemy, item, goal, floor, wall

    /// The sprites that don't come from a character.
    public static let worldTiles: [SpriteName] = [.item, .goal, .floor, .wall]
}

public typealias SpriteSheet = [SpriteName: RGBAImage]

/// The character's pixels, sampled on a grid so palettes stay fast on big photos (about `limit` pixels at most).
public func characterPixels(_ photo: RGBAImage, _ character: Cutout, limit: Int = 12_000) -> [RGB] {
    let step = max(1, Int(Double(character.width * character.height / limit).squareRoot().rounded(.up)))
    var out = [RGB]()
    for y in stride(from: 0, to: character.height, by: step) {
        for x in stride(from: 0, to: character.width, by: step) where character.mask[y * character.width + x] {
            out.append(photo.color(x: x + character.x, y: y + character.y))
        }
    }
    return out
}

/// Shrink one cut-out character to a tileSize sprite: average only character pixels, snap to its own palette, outline it.
public func characterSprite(photo: RGBAImage, character fullCharacter: Cutout, mirrored: Bool = false) -> RGBAImage {
    // Drop the outermost ~1% of the character (at least 1px), where background bleeds into the mask.
    let character = fullCharacter.eroded(by: max(1, max(fullCharacter.width, fullCharacter.height) / 100))
    let pad = 1
    let inner = tileSize - pad * 2
    let scale = Double(inner) / Double(max(character.width, character.height))
    let sw = max(1, Int((Double(character.width) * scale).rounded()))
    let sh = max(1, Int((Double(character.height) * scale).rounded()))
    let ox = pad + (inner - sw) / 2
    let oy = pad + (inner - sh) // stand on the bottom edge
    let palette = kmeans(characterPixels(photo, character).map(punch), k: 16)
    let outline = palette[0].shaded(0.45)
    var out = RGBAImage(width: tileSize, height: tileSize)

    for y in 0..<sh {
        for x in 0..<sw {
            let x0 = Int(Double(x) / scale), x1 = max(x0 + 1, Int(Double(x + 1) / scale))
            let y0 = Int(Double(y) / scale), y1 = max(y0 + 1, Int(Double(y + 1) / scale))
            var r = 0.0, g = 0.0, b = 0.0
            var n = 0, total = 0
            for yy in y0..<min(y1, character.height) {
                for xx in x0..<min(x1, character.width) {
                    total += 1
                    guard character.mask[yy * character.width + xx] else { continue }
                    let c = photo.color(x: xx + character.x, y: yy + character.y)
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

/// Pixels of the photo that belong to no character, sampled on a grid so it stays fast on big photos.
public func backgroundPixels(_ photo: RGBAImage, characters: [Cutout], step: Int = 4) -> [RGB] {
    var out = [RGB]()
    for y in stride(from: 0, to: photo.height, by: step) {
        for x in stride(from: 0, to: photo.width, by: step) where !characters.contains(where: { $0.contains(photoX: x, photoY: y) }) {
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
            let row = y / 16
            if y % 16 == 0 || (x + (row % 2) * 16) % 32 == 0 { t.set(x: x, y: y, mortar) }
        }
    }
    return t
}

/// Colour roles for the item and door templates, taken from the characters.
struct Theme {
    var outline, dark, mid, light, accent, highlight: RGB
}

func theme(photo: RGBAImage, characters: [Cutout]) -> Theme {
    theme(pixels: characters.flatMap { characterPixels(photo, $0) })
}

func theme(pixels px: [RGB]) -> Theme {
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

/// All six sprites for a game. `heroIndex` picks the character the kid plays; the next character is the baddie
/// (mirrored), or the hero itself mirrored when the photo has only one character.
public func buildSpriteSheet(photo: RGBAImage, characters: [Cutout], heroIndex: Int) -> SpriteSheet {
    precondition(!characters.isEmpty)
    let hero = characters[min(max(0, heroIndex), characters.count - 1)]
    let enemy = characters.indices.first { $0 != heroIndex }.map { characters[$0] } ?? hero
    // Characters and items use colour-corrected pixels; floor and walls keep the photo's own warm tones.
    let balanced = whiteBalanced(photo: photo, characters: characters)
    let t = theme(photo: balanced, characters: characters)
    let bgPal = kmeans(backgroundPixels(photo, characters: characters), k: 5)
    return [
        .hero: characterSprite(photo: balanced, character: hero),
        .enemy: characterSprite(photo: balanced, character: enemy, mirrored: true),
        .item: renderTemplate(templates[.item]!, t),
        .goal: renderTemplate(templates[.goal]!, t),
        .floor: stripTexture(photo, from: 0.82, to: 1, palette: bgPal.map { $0.shaded(0.8) }, seed: 1),
        .wall: brickify(stripTexture(photo, from: 0.02, to: 0.3, palette: bgPal.map { $0.shaded(0.55) }, seed: 3),
                        mortar: bgPal[0].shaded(0.3)),
    ]
}

/// One photo and the characters found in it.
public struct CastPhoto: Sendable {
    public var photo: RGBAImage
    public var characters: [Cutout]
    public init(photo: RGBAImage, characters: [Cutout]) {
        self.photo = photo
        self.characters = characters
    }

    /// A sprite per character, colour-corrected using this photo's light.
    public func sprites() -> [RGBAImage] {
        let balanced = whiteBalanced(photo: photo, characters: characters)
        return characters.map { characterSprite(photo: balanced, character: $0) }
    }
}

/// Item, door, floor and wall sprites for a game made from several photos. Item and door colours come from
/// the characters that are playing (`playing`: per photo, the indexes of characters with a role); floor and
/// walls come from the hero's photo.
public func buildWorldSprites(photos: [CastPhoto], playing: [[Int]], heroPhoto: Int) -> SpriteSheet {
    var px = [RGB]()
    for (p, cp) in photos.enumerated() {
        let balanced = whiteBalanced(photo: cp.photo, characters: cp.characters)
        for i in p < playing.count ? playing[p] : [] where i < cp.characters.count {
            px += characterPixels(balanced, cp.characters[i], limit: 3000)
        }
    }
    let t = theme(pixels: px)
    let home = photos[min(max(0, heroPhoto), photos.count - 1)]
    let bgPal = kmeans(backgroundPixels(home.photo, characters: home.characters), k: 5)
    return [
        .item: renderTemplate(templates[.item]!, t),
        .goal: renderTemplate(templates[.goal]!, t),
        .floor: stripTexture(home.photo, from: 0.82, to: 1, palette: bgPal.map { $0.shaded(0.8) }, seed: 1),
        .wall: brickify(stripTexture(home.photo, from: 0.02, to: 0.3, palette: bgPal.map { $0.shaded(0.55) }, seed: 3),
                        mortar: bgPal[0].shaded(0.3)),
    ]
}

/// A sprite flipped left to right (baddies face the hero).
public func mirrored(_ img: RGBAImage) -> RGBAImage {
    var out = img
    for y in 0..<img.height {
        for x in 0..<img.width {
            out.set(x: img.width - 1 - x, y: y, img.color(x: x, y: y), alpha: img.alpha(x: x, y: y))
        }
    }
    return out
}
