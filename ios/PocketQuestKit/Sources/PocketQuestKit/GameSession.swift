/// The rules of play (spec/game-rules.md). Pure state; the app's SpriteKit scene drives the clock
/// and draws it. Kept here so the rules are tested once and match on every platform.
public enum Direction: CaseIterable, Sendable {
    case right, left, down, up

    public var delta: (dx: Int, dy: Int) {
        switch self {
        case .right: (1, 0)
        case .left: (-1, 0)
        case .down: (0, 1)
        case .up: (0, -1)
        }
    }
}

public enum GameEvent: Equatable, Sendable {
    case moved
    case blocked
    case collected(remaining: Int)
    /// The hero bumped into friend number `index` (in `GameSession.friends` order).
    case metFriend(index: Int)
    case exitOpened
    case hurt(heartsLeft: Int)
    case levelComplete
    case gameComplete
    case gameOver
}

public struct GameSession: Sendable {
    public static let startingHearts = 3

    public let spec: GameSpec
    public private(set) var levelIndex = 0
    public private(set) var hero = Pos(x: 1, y: 1)
    public private(set) var items: [Pos] = []
    public private(set) var enemies: [Pos] = []
    public private(set) var hearts = startingHearts
    public private(set) var collected = 0
    /// Where friends stand in each level (from `placeFriends`). Friends don't move or block anyone.
    public let friendPositions: [[Pos]]
    public var friends: [Pos] { levelIndex < friendPositions.count ? friendPositions[levelIndex] : [] }
    private var rng: Mulberry32

    public init(spec: GameSpec, friends: Int = 0) {
        self.spec = spec
        friendPositions = placeFriends(in: spec, count: friends)
        rng = Mulberry32(seed: spec.seed ^ 0x5EED)
        startLevel(0)
    }

    public var level: Level { spec.levels[levelIndex] }
    public var exitOpen: Bool { items.isEmpty }
    public var isLastLevel: Bool { levelIndex == spec.levels.count - 1 }

    /// Begin a level fresh (also used to retry after game over, with full hearts).
    public mutating func startLevel(_ index: Int) {
        levelIndex = index
        hero = level.start
        items = level.items
        enemies = level.enemies
        collected = 0
    }

    public mutating func restoreHearts() { hearts = Self.startingHearts }

    /// The hero tries to step one cell.
    public mutating func move(_ d: Direction) -> [GameEvent] {
        let next = Pos(x: hero.x + d.delta.dx, y: hero.y + d.delta.dy)
        guard level.isOpen(next) else { return [.blocked] }
        hero = next
        var events: [GameEvent] = [.moved]
        if let i = items.firstIndex(of: next) {
            items.remove(at: i)
            collected += 1
            events.append(.collected(remaining: items.count))
            if items.isEmpty { events.append(.exitOpened) }
        }
        if let f = friends.firstIndex(of: next) { events.append(.metFriend(index: f)) }
        if next == level.exit && items.isEmpty {
            events.append(isLastLevel ? .gameComplete : .levelComplete)
        }
        return events
    }

    /// Every baddie takes one step: a random open direction, but half the time the one that gets closest to the hero.
    public mutating func moveEnemies() {
        for i in enemies.indices {
            let e = enemies[i]
            let dirs = Direction.allCases.filter { level.isOpen(Pos(x: e.x + $0.delta.dx, y: e.y + $0.delta.dy)) }
            guard !dirs.isEmpty else { continue }
            var d = dirs[rng.nextInt(dirs.count)]
            if rng.next() < 0.5 {
                d = dirs.min { distanceAfter(e, $0) < distanceAfter(e, $1) }!
            }
            enemies[i] = Pos(x: e.x + d.delta.dx, y: e.y + d.delta.dy)
        }
    }

    private func distanceAfter(_ e: Pos, _ d: Direction) -> Int {
        abs(e.x + d.delta.dx - hero.x) + abs(e.y + d.delta.dy - hero.y)
    }

    /// If a baddie is on the hero, lose a heart and go back to the start. The caller decides when
    /// the hero can be hurt (a short grace period after each hit and at the start of a level).
    public mutating func checkHit() -> GameEvent? {
        guard enemies.contains(hero) else { return nil }
        hearts -= 1
        if hearts <= 0 { return .gameOver }
        hero = level.start
        return .hurt(heartsLeft: hearts)
    }
}
