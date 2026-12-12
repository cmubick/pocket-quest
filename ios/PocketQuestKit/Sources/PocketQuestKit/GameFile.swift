import Foundation

/// The `.pocketquest` file (spec/game-format.md): a zip with manifest.json and sprite PNGs.
/// PNG encoding is the app's job (ImageIO on Apple platforms); this type only packs bytes.
public struct GameManifest: Codable, Equatable, Sendable {
    public static let currentFormat = 1
    public static let currentGenerator = 1

    public var format: Int
    public var id: String
    public var createdAt: String
    public var form: GameForm
    public var seed: UInt32
    public var generator: Int
    /// Everyone in the game. Missing in files from before casts (read as empty: those use hero.png and enemy.png).
    public var cast: [CastMember]

    public init(id: String, createdAt: String, form: GameForm, cast: [CastMember] = []) {
        format = Self.currentFormat
        self.id = id
        self.createdAt = createdAt
        self.form = form
        seed = fnv1a32(form.seedText)
        generator = Self.currentGenerator
        self.cast = cast
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(Int.self, forKey: .format)
        id = try c.decode(String.self, forKey: .id)
        createdAt = try c.decode(String.self, forKey: .createdAt)
        form = try c.decode(GameForm.self, forKey: .form)
        seed = try c.decode(UInt32.self, forKey: .seed)
        generator = try c.decode(Int.self, forKey: .generator)
        cast = try c.decodeIfPresent([CastMember].self, forKey: .cast) ?? []
    }
}

public struct GameFile: Sendable {
    public enum ReadError: Error, Equatable {
        case notAZip, missing(String), newerFormat(Int), unsupportedCompression
    }

    public var manifest: GameManifest
    /// PNG bytes per world sprite (item, goal, floor, wall; hero and enemy are optional).
    public var sprites: [SpriteName: Data]
    /// PNG bytes per cast member id.
    public var castSprites: [String: Data]

    public init(manifest: GameManifest, sprites: [SpriteName: Data], castSprites: [String: Data] = [:]) {
        self.manifest = manifest
        self.sprites = sprites
        self.castSprites = castSprites
    }

    public func encoded() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        var entries = [("manifest.json", try enc.encode(manifest))]
        for name in SpriteName.allCases {
            if let png = sprites[name] { entries.append(("sprites/\(name.rawValue).png", png)) }
        }
        for member in manifest.cast {
            if let png = castSprites[member.id] { entries.append(("sprites/cast/\(member.id).png", png)) }
        }
        return Zip.store(entries)
    }

    public static func decode(_ data: Data) throws -> GameFile {
        let files = try Zip.read(data)
        guard let m = files["manifest.json"] else { throw ReadError.missing("manifest.json") }
        // Check the format before decoding the rest, so a newer file gets a clear message.
        struct Version: Decodable { let format: Int }
        let version = try JSONDecoder().decode(Version.self, from: m)
        guard version.format <= GameManifest.currentFormat else { throw ReadError.newerFormat(version.format) }
        let manifest = try JSONDecoder().decode(GameManifest.self, from: m)
        var sprites = [SpriteName: Data]()
        for name in SpriteName.allCases {
            sprites[name] = files["sprites/\(name.rawValue).png"]
        }
        for name in SpriteName.worldTiles where sprites[name] == nil { throw ReadError.missing("sprites/\(name.rawValue).png") }
        var castSprites = [String: Data]()
        for member in manifest.cast where member.role != .skip {
            guard let png = files["sprites/cast/\(member.id).png"] else { throw ReadError.missing("sprites/cast/\(member.id).png") }
            castSprites[member.id] = png
        }
        if manifest.cast.isEmpty, sprites[.hero] == nil || sprites[.enemy] == nil { throw ReadError.missing("sprites/hero.png") }
        return GameFile(manifest: manifest, sprites: sprites, castSprites: castSprites)
    }
}

/// Minimal zip: stored (uncompressed) entries only. PNGs are already compressed, so this costs nothing.
enum Zip {
    static func store(_ entries: [(String, Data)]) -> Data {
        var out = Data()
        var central = Data()
        for (name, body) in entries {
            let nameBytes = Data(name.utf8)
            let crc = crc32(body)
            let offset = UInt32(out.count)
            out.append(le32: 0x0403_4b50)
            out.append(le16: 20); out.append(le16: 0x0800); out.append(le16: 0) // version, flags (UTF-8), stored
            out.append(le16: 0); out.append(le16: 0x21) // time 00:00, date 1980-01-01
            out.append(le32: crc); out.append(le32: UInt32(body.count)); out.append(le32: UInt32(body.count))
            out.append(le16: UInt16(nameBytes.count)); out.append(le16: 0)
            out.append(nameBytes); out.append(body)

            central.append(le32: 0x0201_4b50)
            central.append(le16: 20); central.append(le16: 20); central.append(le16: 0x0800); central.append(le16: 0)
            central.append(le16: 0); central.append(le16: 0x21)
            central.append(le32: crc); central.append(le32: UInt32(body.count)); central.append(le32: UInt32(body.count))
            central.append(le16: UInt16(nameBytes.count)); central.append(le16: 0); central.append(le16: 0)
            central.append(le16: 0); central.append(le16: 0); central.append(le32: 0)
            central.append(le32: offset)
            central.append(nameBytes)
        }
        let centralOffset = UInt32(out.count)
        out.append(central)
        out.append(le32: 0x0605_4b50)
        out.append(le16: 0); out.append(le16: 0)
        out.append(le16: UInt16(entries.count)); out.append(le16: UInt16(entries.count))
        out.append(le32: UInt32(central.count)); out.append(le32: centralOffset)
        out.append(le16: 0)
        return out
    }

    static func read(_ data: Data) throws -> [String: Data] {
        let d = [UInt8](data)
        func u16(_ i: Int) -> Int { Int(d[i]) | Int(d[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        // Find the end-of-central-directory record (searching back past any comment).
        guard d.count >= 22 else { throw GameFile.ReadError.notAZip }
        var eocd = -1
        for i in stride(from: d.count - 22, through: max(0, d.count - 22 - 65_535), by: -1) where u32(i) == 0x0605_4b50 {
            eocd = i
            break
        }
        guard eocd >= 0 else { throw GameFile.ReadError.notAZip }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        var files = [String: Data]()
        for _ in 0..<count {
            guard p + 46 <= d.count, u32(p) == 0x0201_4b50 else { throw GameFile.ReadError.notAZip }
            let method = u16(p + 10)
            let size = u32(p + 20)
            let nameLen = u16(p + 28), extraLen = u16(p + 30), commentLen = u16(p + 32)
            let local = u32(p + 42)
            let name = String(decoding: d[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            guard method == 0 else { throw GameFile.ReadError.unsupportedCompression }
            guard local + 30 <= d.count, u32(local) == 0x0403_4b50 else { throw GameFile.ReadError.notAZip }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + size <= d.count else { throw GameFile.ReadError.notAZip }
            files[name] = Data(d[start..<(start + size)])
            p += 46 + nameLen + extraLen + commentLen
        }
        return files
    }

    static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in data { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }
}

extension Data {
    mutating func append(le16 v: UInt16) { append(contentsOf: [UInt8(v & 0xFF), UInt8(v >> 8)]) }
    mutating func append(le32 v: UInt32) {
        append(contentsOf: [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)])
    }
}
