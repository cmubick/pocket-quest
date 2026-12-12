import Testing
@testable import PocketQuestKit

/// A fake photo: brown "wood" with a grey block (the toy) in the middle.
private func fakePhoto() -> (RGBAImage, ToyCutout) {
    let w = 120, h = 90
    var img = RGBAImage(width: w, height: h)
    var full = [Bool](repeating: false, count: w * h)
    for y in 0..<h {
        for x in 0..<w {
            let toy = x >= 40 && x < 70 && y >= 20 && y < 80
            full[y * w + x] = toy
            img.set(x: x, y: y, toy ? RGB(140, 140, 145) : RGB(160 + Double(x % 7) * 3, 70, 30))
        }
    }
    return (img, ToyCutout.fromFullMask(full, photoWidth: w, photoHeight: h)!)
}

@Test func cutoutIsCroppedToTheToy() {
    let (_, toy) = fakePhoto()
    #expect(toy.x == 40 && toy.y == 20 && toy.width == 30 && toy.height == 60)
    #expect(toy.area == 30 * 60)
}

@Test func spriteStandsOnTheFloorWithAnOutline() {
    let (photo, toy) = fakePhoto()
    let s = toySprite(photo: photo, toy: toy)
    #expect(s.width == tileSize && s.height == tileSize)
    // Tall toy fills the height: a solid pixel near the bottom centre, transparent far corners.
    #expect(s.alpha(x: 16, y: 29) == 255)
    #expect(s.alpha(x: 0, y: 0) == 0)
    // Outline is darker than the body.
    let body = s.color(x: 16, y: 16)
    let rim = s.color(x: 16, y: 0)
    #expect(s.alpha(x: 16, y: 0) == 255)
    #expect(rim.luminance < body.luminance)
    // Grey plastic stays grey (no brown cast).
    #expect(body.saturation < 0.1)
}

@Test func sheetHasAllSixSprites() {
    let (photo, toy) = fakePhoto()
    let sheet = buildSpriteSheet(photo: photo, toys: [toy], heroIndex: 0)
    #expect(Set(sheet.keys) == Set(SpriteName.allCases))
    for (_, img) in sheet { #expect(img.width == tileSize && img.height == tileSize) }
    // Floor tile is fully opaque and wood-coloured (red > blue).
    let f = sheet[.floor]!.color(x: 5, y: 5)
    #expect(sheet[.floor]!.alpha(x: 5, y: 5) == 255 && f.r > f.b)
}
