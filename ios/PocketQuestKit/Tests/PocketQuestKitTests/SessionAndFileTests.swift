import Foundation
import Testing
@testable import PocketQuestKit

private let form = GameForm(title: "Robo Rescue", heroName: "Bolt", villain: "chompers", collectible: "gears",
                            difficulty: .easy, story: "One. Two. Three. The end!")

/// Shortest path between two open cells (test helper).
private func path(in level: Level, from a: Pos, to b: Pos) -> [Direction]? {
    var prev = [Pos: (Pos, Direction)]()
    var queue = [a]
    var seen: Set<Pos> = [a]
    while !queue.isEmpty {
        let p = queue.removeFirst()
        if p == b { break }
        for d in Direction.allCases {
            let n = Pos(x: p.x + d.delta.dx, y: p.y + d.delta.dy)
            if level.isOpen(n), !seen.contains(n) { seen.insert(n); prev[n] = (p, d); queue.append(n) }
        }
    }
    guard seen.contains(b) else { return nil }
    var out = [Direction]()
    var p = b
    while p != a { let (q, d) = prev[p]!; out.append(d); p = q }
    return out.reversed()
}

@Test func walkingIntoAWallIsBlocked() {
    var s = GameSession(spec: generateGame(form))
    #expect(s.hero == Pos(x: 1, y: 1))
    #expect(s.move(.up) == [.blocked])
    #expect(s.move(.left) == [.blocked])
    #expect(s.hero == Pos(x: 1, y: 1))
}

@Test func collectingEverythingOpensTheExitAndWinsTheGame() throws {
    var s = GameSession(spec: generateGame(form))
    var events = [GameEvent]()
    for levelNumber in 0..<s.spec.levels.count {
        #expect(s.levelIndex == levelNumber)
        // Walk to the exit first: it stays shut while items remain.
        for d in try #require(path(in: s.level, from: s.hero, to: s.level.exit)) { _ = s.move(d) }
        if !s.items.isEmpty { #expect(!s.exitOpen) }
        for item in s.items {
            for d in try #require(path(in: s.level, from: s.hero, to: item)) { events += s.move(d) }
        }
        #expect(s.exitOpen)
        #expect(events.contains(.exitOpened))
        var last = [GameEvent]()
        for d in try #require(path(in: s.level, from: s.hero, to: s.level.exit)) { last = s.move(d) }
        if s.isLastLevel {
            #expect(last.last == .gameComplete)
        } else {
            #expect(last.last == .levelComplete)
            s.startLevel(levelNumber + 1)
        }
        events = []
    }
}

@Test func baddiesStayOnOpenCellsAndAreDeterministic() {
    var a = GameSession(spec: generateGame(form))
    var b = GameSession(spec: generateGame(form))
    for _ in 0..<200 {
        a.moveEnemies(); b.moveEnemies()
        #expect(a.enemies == b.enemies)
        for e in a.enemies { #expect(a.level.isOpen(e)) }
    }
}

@Test func gettingCaughtCostsHeartsThenEndsTheGame() {
    var s = GameSession(spec: generateGame(form))
    var caught = 0
    var last: GameEvent?
    // Stand still and let the baddies come; they lean toward the hero.
    for _ in 0..<5000 where last != .gameOver {
        s.moveEnemies()
        if let e = s.checkHit() { caught += 1; last = e }
    }
    #expect(last == .gameOver)
    #expect(caught == GameSession.startingHearts)
    #expect(s.hearts == 0)
}

@Test func gameFileRoundTrips() throws {
    let manifest = GameManifest(id: "ABC", createdAt: "2026-12-12T19:00:00Z", form: form)
    var sprites = [SpriteName: Data]()
    for (i, n) in SpriteName.allCases.enumerated() { sprites[n] = Data([0x89, 0x50, 0x4E, 0x47, UInt8(i)]) }
    let data = try GameFile(manifest: manifest, sprites: sprites).encoded()
    #expect(data.prefix(4) == Data([0x50, 0x4B, 0x03, 0x04])) // "PK\3\4"
    let back = try GameFile.decode(data)
    #expect(back.manifest == manifest)
    #expect(back.manifest.seed == generateGame(form).seed)
    #expect(back.sprites == sprites)
}

@Test func newerFormatsAreRefused() throws {
    var manifest = GameManifest(id: "X", createdAt: "", form: form)
    manifest.format = 99
    let data = try GameFile(manifest: manifest, sprites: [:]).encoded()
    #expect(throws: GameFile.ReadError.newerFormat(99)) { try GameFile.decode(data) }
}

@Test func crcMatchesKnownValue() {
    #expect(Zip.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
}
