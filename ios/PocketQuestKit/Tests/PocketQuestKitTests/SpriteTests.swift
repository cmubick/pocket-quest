import Testing
@testable import PocketQuestKit

/// A fake photo: brown "wood" with a grey block (the character) in the middle.
private func fakePhoto() -> (RGBAImage, Cutout) {
    let w = 360, h = 270
    var img = RGBAImage(width: w, height: h)
    var full = [Bool](repeating: false, count: w * h)
    for y in 0..<h {
        for x in 0..<w {
            let character = x >= 120 && x < 210 && y >= 60 && y < 240
            full[y * w + x] = character
            img.set(x: x, y: y, character ? RGB(140, 140, 145) : RGB(160 + Double(x % 7) * 3, 70, 30))
        }
    }
    return (img, Cutout.fromFullMask(full, photoWidth: w, photoHeight: h)!)
}

@Test func cutoutIsCroppedToTheCharacter() {
    let (_, character) = fakePhoto()
    #expect(character.x == 120 && character.y == 60 && character.width == 90 && character.height == 180)
    #expect(character.area == 90 * 180)
}

@Test func spriteStandsOnTheFloorWithAnOutline() {
    let (photo, character) = fakePhoto()
    let s = characterSprite(photo: photo, character: character)
    #expect(s.width == tileSize && s.height == tileSize)
    // Tall character fills the height: a solid pixel near the bottom centre, transparent far corners.
    #expect(s.alpha(x: 32, y: 60) == 255)
    #expect(s.alpha(x: 0, y: 0) == 0)
    // Outline is darker than the body.
    let body = s.color(x: 32, y: 32)
    let rim = s.color(x: 32, y: 0)
    #expect(s.alpha(x: 32, y: 0) == 255)
    #expect(rim.luminance < body.luminance)
    // Grey plastic stays grey (no brown cast).
    #expect(body.saturation < 0.1)
}

@Test func sheetHasAllSixSprites() {
    let (photo, character) = fakePhoto()
    let sheet = buildSpriteSheet(photo: photo, characters: [character], heroIndex: 0)
    #expect(Set(sheet.keys) == Set(SpriteName.allCases))
    for (_, img) in sheet { #expect(img.width == tileSize && img.height == tileSize) }
    // Floor tile is fully opaque and wood-coloured (red > blue).
    let f = sheet[.floor]!.color(x: 5, y: 5)
    #expect(sheet[.floor]!.alpha(x: 5, y: 5) == 255 && f.r > f.b)
}

/// Grey plastic under warm indoor light on wood: the sprite should come out grey, not tan.
@Test func warmLightDoesNotTurnGreyBrown() {
    let w = 360, h = 270
    var img = RGBAImage(width: w, height: h)
    var full = [Bool](repeating: false, count: w * h)
    for y in 0..<h {
        for x in 0..<w {
            let character = x >= 120 && x < 210 && y >= 60 && y < 240
            full[y * w + x] = character
            // Light grey and dark grey stripes, both tinted warm (like the LEGO photos).
            let grey = (y / 6) % 2 == 0 ? RGB(190, 160, 130) : RGB(95, 78, 62)
            img.set(x: x, y: y, character ? grey : RGB(170, 75, 32))
        }
    }
    let character = Cutout.fromFullMask(full, photoWidth: w, photoHeight: h)!
    let sheet = buildSpriteSheet(photo: img, characters: [character], heroIndex: 0)
    let hero = sheet[.hero]!
    var maxSat = 0.0
    for y in 4..<60 { for x in 20..<44 where hero.alpha(x: x, y: y) > 0 { maxSat = max(maxSat, hero.color(x: x, y: y).saturation) } }
    #expect(maxSat < 0.12, "grey character came out coloured (saturation \(maxSat))")
}

/// A character that is colourful all over keeps its colour.
@Test func colourfulCharactersKeepTheirColour() {
    let w = 60, h = 60
    var img = RGBAImage(width: w, height: h)
    var full = [Bool](repeating: false, count: w * h)
    for y in 0..<h { for x in 0..<w {
        let character = x >= 20 && x < 40 && y >= 10 && y < 50
        full[y * w + x] = character
        img.set(x: x, y: y, character ? RGB(220, 40, 40) : RGB(200, 200, 200))
    } }
    let character = Cutout.fromFullMask(full, photoWidth: w, photoHeight: h)!
    #expect(WhiteBalance.estimate(photo: img, characters: [character]) == .identity)
    let c = characterSprite(photo: whiteBalanced(photo: img, characters: [character]), character: character).color(x: 32, y: 32)
    #expect(c.r > 150 && c.g < 80)
}
