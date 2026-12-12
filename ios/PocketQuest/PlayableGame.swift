import PocketQuestKit

/// A saved game, unpacked and ready to play: levels rebuilt from the form, sprites decoded.
struct PlayableGame {
    let spec: GameSpec
    let hero: RGBAImage
    /// Baddie sprites, facing left. Enemies take turns using them.
    let baddies: [RGBAImage]
    let friends: [(name: String, sprite: RGBAImage)]
    let world: SpriteSheet

    /// Friends standing in each level (the rest wait for a later level).
    static let friendsPerLevel = 3

    init(file: GameFile) {
        let m = file.manifest
        spec = generateGame(m.form)
        func sprite(_ id: String) -> RGBAImage? { file.castSprites[id].flatMap(decodePNG) }
        let blank = RGBAImage(width: tileSize, height: tileSize)
        var world = SpriteSheet()
        for name in SpriteName.allCases { world[name] = file.sprites[name].flatMap(decodePNG) ?? blank }
        self.world = world

        if let h = m.cast.hero, let s = sprite(h.id) {
            hero = s
            let b = m.cast.baddies.compactMap { sprite($0.id) }.map(mirrored)
            baddies = b.isEmpty ? [mirrored(s)] : b
            friends = m.cast.friends.compactMap { f in sprite(f.id).map { (f.name.isEmpty ? "Friend" : f.name, $0) } }
        } else {
            // Files from before casts: one hero and one baddie sprite.
            hero = world[.hero] ?? blank
            baddies = [world[.enemy] ?? blank]
            friends = []
        }
    }

    var friendSlots: Int { min(friends.count, Self.friendsPerLevel) }

    /// Which friend stands in slot `slot` of level `level`: they take turns so everyone appears.
    func friend(level: Int, slot: Int) -> (name: String, sprite: RGBAImage) {
        friends[(level * Self.friendsPerLevel + slot) % friends.count]
    }
}
