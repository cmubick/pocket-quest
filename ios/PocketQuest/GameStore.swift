import CoreGraphics
import Foundation
import ImageIO
import PocketQuestKit
import UniformTypeIdentifiers

/// A saved game on the shelf.
struct SavedGame: Identifiable, Sendable {
    var file: GameFile
    var id: String { file.manifest.id }
    var title: String { file.manifest.form.title }
    /// The hero's sprite, for the shelf.
    var heroSprite: RGBAImage? {
        if let hero = file.manifest.cast.hero, let png = file.castSprites[hero.id] { return decodePNG(png) }
        return file.sprites[.hero].flatMap(decodePNG)
    }
}

/// Games live in Documents/Games/<id>.pocketquest. Nothing leaves the device.
enum GameStore {
    static var folder: URL {
        URL.documentsDirectory.appending(path: "Games", directoryHint: .isDirectory)
    }

    static func url(for id: String) -> URL { folder.appending(path: "\(id).pocketquest") }

    /// Newest first. Files that can't be read are skipped.
    static func list() -> [SavedGame] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "pocketquest" }
            .compactMap { url in (try? Data(contentsOf: url)).flatMap { try? GameFile.decode($0) } }
            .map(SavedGame.init)
            .sorted { $0.file.manifest.createdAt > $1.file.manifest.createdAt }
    }

    static func save(_ file: GameFile) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try file.encoded().write(to: url(for: file.manifest.id), options: .atomic)
    }

    static func delete(_ id: String) {
        try? FileManager.default.removeItem(at: url(for: id))
    }
}

func encodePNG(_ image: RGBAImage) -> Data? {
    guard let cg = image.cgImage else { return nil }
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(dest, cg, nil)
    return CGImageDestinationFinalize(dest) ? data as Data : nil
}

func decodePNG(_ data: Data) -> RGBAImage? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
          let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    return RGBAImage(cgImage: cg, maxSide: tileSize)
}
