import Foundation
import Testing
@testable import PocketQuestKit

/// These vectors are copied from spec/test-vectors. Every platform must reproduce them exactly.
private func vector<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Vectors"))
    return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
}

private struct RandomVectors: Decodable {
    struct HashCase: Decodable { let text: String; let fnv1a32: UInt32 }
    struct RandomCase: Decodable { let seed: UInt32; let first10: [Double] }
    let hashes: [HashCase]
    let randoms: [RandomCase]
}

private struct GameVector: Decodable {
    struct LevelVector: Decodable {
        let name: String
        let intro: String
        let map: [String]
        let start: Pos
        let exit: Pos
        let items: [Pos]
        let enemies: [Pos]
    }
    let form: GameForm
    let seedText: String
    let seed: UInt32
    let sentences: [String]
    let ending: String
    let levels: [LevelVector]
}

@Test func hashesMatchSpec() throws {
    for c in try vector("random", as: RandomVectors.self).hashes {
        #expect(fnv1a32(c.text) == c.fnv1a32, "hash of \(c.text.debugDescription)")
    }
}

@Test func randomStreamMatchesSpec() throws {
    for c in try vector("random", as: RandomVectors.self).randoms {
        var r = Mulberry32(seed: c.seed)
        let got = (0..<10).map { _ in r.next() }
        #expect(got == c.first10, "seed \(c.seed)")
    }
}

@Test func gamesMatchSpec() throws {
    for v in try vector("games", as: [GameVector].self) {
        #expect(v.form.seedText == v.seedText)
        #expect(splitSentences(v.form.story) == v.sentences)
        let game = generateGame(v.form)
        #expect(game.seed == v.seed)
        #expect(game.ending == v.ending)
        try #require(game.levels.count == v.levels.count)
        for (got, want) in zip(game.levels, v.levels) {
            #expect(got.name == want.name)
            #expect(got.intro == want.intro)
            #expect(got.map.map { String($0.map(\.rawValue)) } == want.map, "\(v.form.title) \(want.name) map")
            #expect(got.start == want.start)
            #expect(got.exit == want.exit)
            #expect(got.items == want.items, "\(v.form.title) \(want.name) items")
            #expect(got.enemies == want.enemies, "\(v.form.title) \(want.name) enemies")
        }
    }
}

@Test func everyLevelIsWinnable() {
    for d in Difficulty.allCases {
        let game = generateGame(GameForm(title: "T", heroName: "H", villain: "v", collectible: "c", difficulty: d,
                                         story: "One. Two. Three. Four. Five."))
        for level in game.levels {
            let open = Set(reachable(level.map, from: level.start))
            #expect(open.contains(level.exit))
            for p in level.items + level.enemies { #expect(open.contains(p)) }
        }
    }
}
