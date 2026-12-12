/// FNV-1a 32-bit over the UTF-8 bytes of `text` (spec/level-generator.md §2).
public func fnv1a32(_ text: String) -> UInt32 {
    var h: UInt32 = 0x811c_9dc5
    for b in text.utf8 {
        h ^= UInt32(b)
        h = h &* 0x0100_0193
    }
    return h
}

/// mulberry32 (spec/level-generator.md §3). Small, fast and identical on every platform.
public struct Mulberry32: Sendable {
    private var a: UInt32

    public init(seed: UInt32) { a = seed }

    /// A double in [0, 1).
    public mutating func next() -> Double {
        a = a &+ 0x6D2B_79F5
        var t = (a ^ (a >> 15)) &* (a | 1)
        t = (t &+ ((t ^ (t >> 7)) &* (t | 61))) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296.0
    }

    /// floor(next() * n)
    public mutating func nextInt(_ n: Int) -> Int {
        Int((next() * Double(n)).rounded(.down))
    }
}
