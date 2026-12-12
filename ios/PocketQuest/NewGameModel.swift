import Observation
import PocketQuestKit
import SwiftUI
import UIKit

/// Everything the kid is putting together for one game: photos, the cast found in them, and the story form.
/// Also used to edit a saved game, without its photos (those are never kept).
@MainActor @Observable
final class NewGameModel: Identifiable {
    struct Character: Identifiable {
        let id: String
        let photoIndex: Int?      // nil when editing a saved game
        let characterIndex: Int
        let sprite: RGBAImage
    }

    static let maxPhotos = 6

    let id = UUID()
    private(set) var photos: [CastPhoto] = []
    private(set) var characters: [Character] = []
    var cast: [CastMember] = []
    var title = ""
    var collectible = ""
    var difficulty = Difficulty.easy
    var story = ""
    private(set) var busy = 0
    var message: String?

    /// Set when editing: the saved game's id, date and world tiles.
    private var existing: GameFile?

    init() {}

    init(editing file: GameFile) {
        existing = file
        let m = file.manifest
        title = m.form.title
        collectible = m.form.collectible
        difficulty = m.form.difficulty
        story = m.form.story
        for (i, member) in m.cast.enumerated() {
            guard let png = file.castSprites[member.id], let sprite = decodePNG(png) else { continue }
            characters.append(Character(id: member.id, photoIndex: nil, characterIndex: i, sprite: sprite))
            cast.append(member)
        }
    }

    var isEditing: Bool { existing != nil }
    var canAddPhotos: Bool { !isEditing && photos.count + busy < Self.maxPhotos }
    var hasHero: Bool { cast.hero != nil }

    func sprite(for id: String) -> RGBAImage? { characters.first { $0.id == id }?.sprite }

    func member(_ id: String) -> Binding<CastMember> {
        Binding(get: { self.cast.first { $0.id == id }! },
                set: { new in if let i = self.cast.firstIndex(where: { $0.id == id }) { self.cast[i] = new } })
    }

    func setRole(_ role: Role, for id: String) {
        if role == .hero { cast = cast.makingHero(id); return }
        guard let i = cast.firstIndex(where: { $0.id == id }) else { return }
        cast[i].role = role
        if playingCount > [CastMember].maxInGame { cast[i].role = .skip; message = "A game can have up to 8 characters." }
    }

    var playingCount: Int { cast.filter { $0.role != .skip }.count }

    /// Find the characters in each photo and add them to the cast.
    func add(_ photoData: [Data]) async {
        message = nil
        for data in photoData.prefix(Self.maxPhotos - photos.count - busy) {
            busy += 1
            let found: CastPhoto? = await Task.detached(priority: .userInitiated) {
                guard let cg = UIImage(data: data)?.uprightCGImage else { return nil }
                return try? CharacterFinder.find(in: cg)
            }.value
            busy -= 1
            guard let found else {
                message = "I couldn't spot any characters in one photo. Try one with a plain background behind them."
                continue
            }
            let sprites = await Task.detached(priority: .userInitiated) { found.sprites() }.value
            let p = photos.count
            photos.append(found)
            for (i, sprite) in sprites.enumerated() {
                let id = "p\(p)c\(i)"
                characters.append(Character(id: id, photoIndex: p, characterIndex: i, sprite: sprite))
                cast.append(CastMember(id: id, name: "", role: .baddie))
            }
            cast = cast.withDefaultRoles()
        }
    }

    /// The form with defaults for anything left blank, and names from the cast.
    var form: GameForm {
        func clean(_ s: String, _ fallback: String) -> String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? fallback : t
        }
        let base = GameForm(title: clean(title, "My Quest"), heroName: "Hero", villain: "baddies",
                            collectible: clean(collectible, "stars"), difficulty: difficulty,
                            story: clean(story, ""))
        return applyCast(cleanCast, to: base)
    }

    /// Playing characters only, names trimmed.
    var cleanCast: [CastMember] {
        cast.filter { $0.role != .skip }.map { m in
            var m = m
            m.name = m.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return m
        }
    }

    /// Build the sprites, write the file and return it.
    func save() async throws -> GameFile {
        let cast = cleanCast
        var castSprites = [String: Data]()
        for m in cast { if let s = sprite(for: m.id), let png = encodePNG(s) { castSprites[m.id] = png } }

        var tiles = [SpriteName: Data]()
        if let existing, photos.isEmpty {
            tiles = existing.sprites
        } else {
            let photos = photos
            let playing = photos.indices.map { p in
                characters.filter { c in c.photoIndex == p && cast.contains { $0.id == c.id } }.map(\.characterIndex)
            }
            let heroPhoto = characters.first { $0.id == cast.hero?.id }?.photoIndex ?? 0
            let world = await Task.detached(priority: .userInitiated) {
                buildWorldSprites(photos: photos, playing: playing, heroPhoto: heroPhoto)
            }.value
            for (name, img) in world { tiles[name] = encodePNG(img) }
        }
        let manifest = GameManifest(
            id: existing?.manifest.id ?? UUID().uuidString,
            createdAt: existing?.manifest.createdAt ?? Date.now.ISO8601Format(),
            form: form, cast: cast)
        let file = GameFile(manifest: manifest, sprites: tiles, castSprites: castSprites)
        try GameStore.save(file)
        return file
    }
}
