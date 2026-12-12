import Testing
@testable import PocketQuestKit

/// A phone photo of a drawing: off-white paper with a soft shadow, and two characters drawn as
/// dark outlines. One is coloured in, the other is just an outline with paper showing inside.
private func drawingPhoto() -> RGBAImage {
    let w = 400, h = 300
    var img = RGBAImage(width: w, height: h)
    for y in 0..<h {
        for x in 0..<w {
            let shade = 235 - Double(x) / 40 - Double(y) / 30 // paper isn't evenly lit
            img.set(x: x, y: y, RGB(shade, shade - 3, shade - 10))
        }
    }
    func ellipse(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int, fill: RGB?) {
        for y in (cy - ry - 3)...(cy + ry + 3) {
            for x in (cx - rx - 3)...(cx + rx + 3) {
                let d = (Double(x - cx) / Double(rx)) * (Double(x - cx) / Double(rx)) + (Double(y - cy) / Double(ry)) * (Double(y - cy) / Double(ry))
                if abs(d.squareRoot() - 1) < 0.06 { img.set(x: x, y: y, RGB(30, 30, 40)) } // pen line
                else if d < 1, let fill { img.set(x: x, y: y, fill) }
            }
        }
    }
    ellipse(110, 160, 55, 95, fill: RGB(60, 150, 70))   // green coloured-in monster
    ellipse(290, 170, 60, 80, fill: nil)                  // outline-only ghost
    ellipse(275, 150, 8, 8, fill: RGB(30, 30, 40))        // ghost's eye
    return img
}

@Test func paperIsRecognised() {
    #expect(Segmenter.isPaper(drawingPhoto()))
}

@Test func findsBothDrawnCharactersIncludingTheOutlineOne() throws {
    let photo = drawingPhoto()
    let found = Segmenter.findCharacters(in: photo)
    try #require(found.count == 2)
    let (left, right) = (found[0], found[1])
    #expect(abs(left.x + left.width / 2 - 110) < 12)
    #expect(abs(right.x + right.width / 2 - 290) < 12)
    // The outline-only ghost is filled in, not just its line: most of its ellipse is in the mask.
    let ellipseArea = Double.pi * 60 * 80
    #expect(Double(right.area) > ellipseArea * 0.85)
    // And its sprite is solid in the middle, where the paper showed through.
    let sprite = characterSprite(photo: photo, character: right)
    #expect(sprite.alpha(x: 32, y: 36) == 255)
}

@Test func woodPhotoIsNotPaper() {
    var img = RGBAImage(width: 100, height: 80)
    for y in 0..<80 { for x in 0..<100 { img.set(x: x, y: y, RGB(170, 75, 32)) } }
    #expect(!Segmenter.isPaper(img))
}
