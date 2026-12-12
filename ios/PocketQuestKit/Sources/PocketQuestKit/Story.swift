import Foundation

public enum Difficulty: String, Codable, CaseIterable, Sendable {
    case easy, normal, hard
}

/// What the kid fills in. See spec/level-generator.md §1.
public struct GameForm: Codable, Equatable, Sendable {
    public var title: String
    public var heroName: String
    public var villain: String
    public var collectible: String
    public var difficulty: Difficulty
    public var story: String

    public init(title: String, heroName: String, villain: String, collectible: String, difficulty: Difficulty, story: String) {
        self.title = title
        self.heroName = heroName
        self.villain = villain
        self.collectible = collectible
        self.difficulty = difficulty
        self.story = story
    }

    /// The text the seed is hashed from (spec §2).
    public var seedText: String {
        [title, heroName, villain, collectible, difficulty.rawValue, story].joined(separator: "\n")
    }
}

/// Collapse whitespace, then split after . ! ? (spec §4 steps 1–2).
public func splitSentences(_ story: String) -> [String] {
    var collapsed = ""
    var inSpace = false
    for ch in story {
        if ch.isWhitespace {
            if !inSpace { collapsed.append(" ") }
            inSpace = true
        } else {
            collapsed.append(ch)
            inSpace = false
        }
    }
    var sentences: [String] = []
    var current = ""
    var previous: Character?
    for ch in collapsed {
        if ch == " ", let p = previous, p == "." || p == "!" || p == "?" {
            sentences.append(current)
            current = ""
        } else {
            current.append(ch)
        }
        previous = ch
    }
    sentences.append(current)
    return sentences
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
}

/// Spread sentences over `count` levels; the last sentence becomes the ending when there are spare ones (spec §4).
public func chapters(_ story: String, count: Int) -> (intros: [String], ending: String) {
    var s = splitSentences(story)
    let ending = s.count > count ? s.removeLast() : ""
    let intros = (0..<count).map { i in
        s[(i * s.count / count)..<((i + 1) * s.count / count)].joined(separator: " ")
    }
    return (intros, ending)
}
