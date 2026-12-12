import Foundation
import Testing
@testable import PocketQuestKit

private let form = GameForm(title: "Park Day", heroName: "Hero", villain: "baddies", collectible: "acorns",
                            difficulty: .normal, story: "We went to the park. A squirrel stole the acorns. Get them back!")

private func members(_ n: Int) -> [CastMember] {
    (0..<n).map { CastMember(id: "c\($0)", name: "Name \($0)", role: .baddie) }
}

@Test func firstCharacterIsTheHeroByDefaultAndExtrasAreSkipped() {
    let cast = members(10).withDefaultRoles()
    #expect(cast.hero?.id == "c0")
    #expect(cast.filter { $0.role != .skip }.count == 8)
    #expect(cast[9].role == .skip)
}

@Test func choosingANewHeroDemotesTheOldOne() {
    let cast = members(3).withDefaultRoles().makingHero("c2")
    #expect(cast.hero?.id == "c2")
    #expect(cast[0].role == .baddie)
    #expect(cast.filter { $0.role == .hero }.count == 1)
}

@Test func castNamesFeedTheForm() {
    var cast = members(3).withDefaultRoles()
    cast[0].name = "Mia"; cast[1].name = "Rex"; cast[2].name = "Spike"
    let f = applyCast(cast, to: form)
    #expect(f.heroName == "Mia")
    #expect(f.villain == "Rex, Spike")
}

@Test func friendsStandOnFreeCellsAndDontChangeTheLevels() {
    let spec = generateGame(form)
    let again = generateGame(form)
    let spots = placeFriends(in: spec, count: 2)
    #expect(spots == placeFriends(in: again, count: 2))
    for (level, friends) in zip(spec.levels, spots) {
        #expect(friends.count == 2)
        for f in friends {
            #expect(level.isOpen(f))
            #expect(f != level.start && f != level.exit && !level.items.contains(f) && !level.enemies.contains(f))
        }
    }
    // Same walls and items with or without friends: the session just adds them.
    let s = GameSession(spec: spec, friends: 2)
    #expect(s.level.items == spec.levels[0].items)
    #expect(s.friends == spots[0])
}

@Test func walkingOntoAFriendSaysHello() throws {
    var s = GameSession(spec: generateGame(form), friends: 1)
    let friend = try #require(s.friends.first)
    // Walk there on the shortest route.
    var prev = [Pos: (Pos, Direction)]()
    var queue = [s.hero]; var seen: Set<Pos> = [s.hero]
    while !queue.isEmpty {
        let p = queue.removeFirst()
        for d in Direction.allCases {
            let n = Pos(x: p.x + d.delta.dx, y: p.y + d.delta.dy)
            if s.level.isOpen(n), !seen.contains(n) { seen.insert(n); prev[n] = (p, d); queue.append(n) }
        }
    }
    var route = [Direction](); var p = friend
    while p != s.hero { let (q, d) = prev[p]!; route.append(d); p = q }
    var last = [GameEvent]()
    for d in route.reversed() { last = s.move(d) }
    #expect(last.contains(.metFriend(index: 0)))
    #expect(friendLine(friend: "Pip", form: form, level: 0, exitOpen: false).hasPrefix("Pip: "))
}

@Test func gameFileKeepsTheCast() throws {
    let png = Data([0x89, 0x50, 0x4E, 0x47])
    var cast = members(3).withDefaultRoles()
    cast[2].role = .skip
    let manifest = GameManifest(id: "G", createdAt: "2026-12-12T00:00:00Z", form: form, cast: cast)
    var tiles = [SpriteName: Data]()
    for n in SpriteName.worldTiles { tiles[n] = png }
    let file = GameFile(manifest: manifest, sprites: tiles, castSprites: ["c0": png, "c1": png])
    let back = try GameFile.decode(try file.encoded())
    #expect(back.manifest.cast == cast)
    #expect(back.castSprites.keys.sorted() == ["c0", "c1"])
}

@Test func worldSpritesFromSeveralPhotos() {
    func photo(_ bg: RGB, _ fg: RGB) -> CastPhoto {
        var img = RGBAImage(width: 120, height: 90)
        var mask = [Bool](repeating: false, count: 40 * 50)
        for y in 0..<90 { for x in 0..<120 { img.set(x: x, y: y, bg) } }
        for y in 0..<50 { for x in 0..<40 { img.set(x: 40 + x, y: 20 + y, fg); mask[y * 40 + x] = true } }
        return CastPhoto(photo: img, characters: [Cutout(x: 40, y: 20, width: 40, height: 50, mask: mask)])
    }
    let photos = [photo(RGB(150, 90, 40), RGB(200, 40, 40)), photo(RGB(240, 240, 235), RGB(40, 60, 200))]
    let world = buildWorldSprites(photos: photos, playing: [[0], [0]], heroPhoto: 1)
    #expect(Set(world.keys) == Set(SpriteName.worldTiles))
    // The floor comes from the hero's photo (light paper), not the wood one.
    #expect(world[.floor]!.color(x: 5, y: 5).luminance > 120)
    #expect(photos[1].sprites().count == 1)
}
