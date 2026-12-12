// Mac command-line check of the iOS art pipeline: runs the app's CharacterFinder (Vision) and the
// sprite builder on photos and writes the sprites as PNGs (each 256 px wide) so you can look at them.
//
// Run with Tools/sprite-preview.sh (it compiles this with the app and kit sources):
//   ios/Tools/sprite-preview.sh out-dir photo1.jpg photo2.jpg ...
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct SpritePreview {
    static func main() throws {
        let args = CommandLine.arguments.dropFirst()
        guard let outDir = args.first, args.count >= 2 else {
            print("usage: sprite-preview out-dir photo.jpg [...]")
            exit(2)
        }
        try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
        for path in args.dropFirst() {
            let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                           kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: 4096] as CFDictionary
            guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options) else {
                print("\(name): can't read"); continue
            }
            let start = Date()
            do {
                let result = try CharacterFinder.find(in: image)
                let found = Date().timeIntervalSince(start)
                print("\(name): \(result.characters.count) characters in \(String(format: "%.2f", found))s, boxes:",
                      result.characters.map { "(\($0.x),\($0.y) \($0.width)x\($0.height))" }.joined(separator: " "))
                for hero in result.characters.indices {
                    let sheet = buildSpriteSheet(photo: result.photo, characters: result.characters, heroIndex: hero)
                    let strip = SpriteName.allCases.map { sheet[$0]! }
                    try writePNG(hstack(strip, scale: 256 / tileSize), to: "\(outDir)/\(name)-hero\(hero).png")
                }
            } catch {
                print("\(name): \(error)")
            }
        }
    }

    static func hstack(_ images: [RGBAImage], scale: Int) -> RGBAImage {
        let gap = 2
        let w = images.reduce(0) { $0 + ($1.width + gap) * scale }, h = (images.map(\.height).max() ?? 0) * scale
        var out = RGBAImage(width: w, height: h)
        for y in 0..<h { for x in 0..<w { out.set(x: x, y: y, RGB(60, 60, 70)) } }
        var ox = 0
        for img in images {
            for y in 0..<img.height * scale {
                for x in 0..<img.width * scale where img.alpha(x: x / scale, y: y / scale) > 0 {
                    out.set(x: ox + x, y: y, img.color(x: x / scale, y: y / scale))
                }
            }
            ox += (img.width + gap) * scale
        }
        return out
    }

    static func writePNG(_ img: RGBAImage, to path: String) throws {
        guard let cg = img.cgImage,
              let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(dest, cg, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }
}
