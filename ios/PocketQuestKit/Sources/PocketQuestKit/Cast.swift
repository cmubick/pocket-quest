import Foundation

/// What a character does in the game. The kid picks one for every character found in their photos.
public enum Role: String, Codable, CaseIterable, Sendable {
    case hero, baddie, friend, skip
}

/// One character in the game's cast. Its sprite is stored next to it in the game file (`sprites/cast/<id>.png`).
public struct CastMember: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var role: Role

    public init(id: String, name: String, role: Role) {
        self.id = id
        self.name = name
        self.role = role
    }
}

public extension Array where Element == CastMember {
    var hero: CastMember? { first { $0.role == .hero } }
    var baddies: [CastMember] { filter { $0.role == .baddie } }
    var friends: [CastMember] { filter { $0.role == .friend } }

    /// The most characters that can be in one game.
    static var maxInGame: Int { 8 }

    /// Default roles for newly found characters: the first is the hero, the rest are baddies, and any past
    /// `maxInGame` are skipped. Existing choices are kept.
    func withDefaultRoles() -> [CastMember] {
        var out = self
        if !out.contains(where: { $0.role == .hero }), let i = out.firstIndex(where: { $0.role != .skip }) {
            out[i].role = .hero
        }
        var playing = 0
        for i in out.indices where out[i].role != .skip {
            playing += 1
            if playing > Self.maxInGame { out[i].role = .skip }
        }
        return out
    }

    /// Make `id` the hero. The old hero becomes a baddie, so nobody silently disappears.
    func makingHero(_ id: String) -> [CastMember] {
        map { m in
            var m = m
            if m.id == id { m.role = .hero } else if m.role == .hero { m.role = .baddie }
            return m
        }
    }
}

/// Fill the story form's hero and baddie names from the cast, so the seed (and so the levels) follow the cast.
public func applyCast(_ cast: [CastMember], to form: GameForm) -> GameForm {
    var f = form
    if let hero = cast.hero, !hero.name.isEmpty { f.heroName = hero.name }
    let names = cast.baddies.map(\.name).filter { !$0.isEmpty }
    if !names.isEmpty { f.villain = names.joined(separator: ", ") }
    return f
}

/// Where friends stand. A separate random stream from the level generator, so adding friends never changes a
/// level's walls, items or baddies (spec/level-generator.md §8). Friends never stand on the start, the exit,
/// an item or a baddie, and never right next to the start.
public func placeFriends(in spec: GameSpec, count: Int) -> [[Pos]] {
    guard count > 0 else { return spec.levels.map { _ in [] } }
    var rng = Mulberry32(seed: spec.seed ^ 0xF12E_D5)
    return spec.levels.map { level in
        var pool = reachable(level.map, from: level.start).filter { p in
            p != level.exit && !level.items.contains(p) && !level.enemies.contains(p)
                && abs(p.x - level.start.x) + abs(p.y - level.start.y) > 2
        }
        if pool.count > 1 {
            for i in stride(from: pool.count - 1, to: 0, by: -1) { pool.swapAt(i, rng.nextInt(i + 1)) }
        }
        return Array(pool.prefix(count))
    }
}

/// What a friend says when the hero bumps into them. Simple hints that use the kid's own words.
public func friendLine(friend: String, form: GameForm, level: Int, exitOpen: Bool) -> String {
    if exitOpen { return "\(friend): You got them all! Run for the door!" }
    let lines = [
        "\(friend): Grab all the \(form.collectible) and the door will open!",
        "\(friend): Watch out for the \(form.villain)!",
        "\(friend): Go, \(form.heroName), go! I believe in you!",
        "\(friend): I'll keep a lookout. You find the \(form.collectible)!",
    ]
    return lines[level % lines.count]
}
