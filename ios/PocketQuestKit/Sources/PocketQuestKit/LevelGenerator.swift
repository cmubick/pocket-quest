public let mapWidth = 16
public let mapHeight = 12

public struct Pos: Codable, Hashable, Sendable {
    public var x: Int
    public var y: Int
    public init(x: Int, y: Int) { self.x = x; self.y = y }
}

public enum Cell: Character, Sendable {
    case wall = "#"
    case open = "."
}

public struct Level: Sendable {
    public var name: String
    public var intro: String
    /// map[y][x]
    public var map: [[Cell]]
    public var start: Pos
    public var exit: Pos
    public var items: [Pos]
    public var enemies: [Pos]

    public func isOpen(_ p: Pos) -> Bool {
        p.y >= 0 && p.y < map.count && p.x >= 0 && p.x < map[p.y].count && map[p.y][p.x] == .open
    }
}

public struct GameSpec: Sendable {
    public var form: GameForm
    public var seed: UInt32
    public var levels: [Level]
    public var ending: String
}

struct DifficultySettings {
    let levels: Int
    let wallChance: Double
    let items: Int
    let enemies: [Int]

    static func of(_ d: Difficulty) -> DifficultySettings {
        switch d {
        case .easy: DifficultySettings(levels: 3, wallChance: 0.14, items: 3, enemies: [1, 1, 2])
        case .normal: DifficultySettings(levels: 3, wallChance: 0.18, items: 4, enemies: [1, 2, 3])
        case .hard: DifficultySettings(levels: 4, wallChance: 0.22, items: 5, enemies: [2, 3, 4, 5])
        }
    }
}

/// Breadth-first flood fill: right, left, down, up (spec §6 step 3).
func reachable(_ map: [[Cell]], from start: Pos) -> [Pos] {
    var seen: Set<Pos> = [start]
    var out = [start]
    var i = 0
    while i < out.count {
        let p = out[i]
        i += 1
        for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            let n = Pos(x: p.x + dx, y: p.y + dy)
            guard n.y >= 0, n.y < map.count, n.x >= 0, n.x < map[n.y].count,
                  map[n.y][n.x] == .open, !seen.contains(n) else { continue }
            seen.insert(n)
            out.append(n)
        }
    }
    return out
}

private func distance(_ a: Pos, _ b: Pos) -> Int { abs(a.x - b.x) + abs(a.y - b.y) }

func buildLevel(_ rng: inout Mulberry32, wallChance: Double, items nItems: Int, enemies nEnemies: Int)
    -> (map: [[Cell]], start: Pos, exit: Pos, items: [Pos], enemies: [Pos]) {
    while true {
        var map = [[Cell]]()
        for y in 0..<mapHeight {
            var row = [Cell]()
            for x in 0..<mapWidth {
                let border = x == 0 || y == 0 || x == mapWidth - 1 || y == mapHeight - 1
                row.append(border || rng.next() < wallChance ? .wall : .open)
            }
            map.append(row)
        }
        let start = Pos(x: 1, y: 1)
        map[1][1] = .open
        map[1][2] = .open
        map[2][1] = .open
        let open = reachable(map, from: start)
        if open.count * 2 < mapWidth * mapHeight { continue }
        let exit = open[open.count - 1]
        var pool = open.dropFirst().dropLast().filter { distance($0, start) > 3 }
        if pool.count > 1 {
            for i in stride(from: pool.count - 1, to: 0, by: -1) {
                pool.swapAt(i, rng.nextInt(i + 1))
            }
        }
        let enemies = Array(pool.filter { distance($0, start) >= 7 }.prefix(nEnemies))
        let items = Array(pool.filter { !enemies.contains($0) }.prefix(nItems))
        return (map, start, exit, items, enemies)
    }
}

/// Build the whole game from the form (spec/level-generator.md). Same form in, same game out.
public func generateGame(_ form: GameForm) -> GameSpec {
    let seed = fnv1a32(form.seedText)
    var rng = Mulberry32(seed: seed)
    let cfg = DifficultySettings.of(form.difficulty)
    let (intros, ending) = chapters(form.story, count: cfg.levels)
    var levels = [Level]()
    for (i, intro) in intros.enumerated() {
        let built = buildLevel(&rng, wallChance: cfg.wallChance, items: cfg.items,
                               enemies: i < cfg.enemies.count ? cfg.enemies[i] : cfg.enemies[cfg.enemies.count - 1])
        levels.append(Level(
            name: "Chapter \(i + 1)",
            intro: intro.isEmpty ? "\(form.heroName) presses on." : intro,
            map: built.map, start: built.start, exit: built.exit, items: built.items, enemies: built.enemies
        ))
    }
    return GameSpec(
        form: form, seed: seed, levels: levels,
        ending: ending.isEmpty
            ? "\(form.heroName) gathered every \(form.collectible) and the \(form.villain) were no more. The end."
            : ending
    )
}
