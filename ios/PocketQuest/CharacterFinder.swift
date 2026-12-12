import CoreGraphics
import CoreVideo
import PocketQuestKit
import Vision

/// Finds every character in one photo, all on the device:
/// - people, one character per person (Vision person instance masks; no face recognition, nothing stored but the sprite);
/// - everything else Vision can lift (toys, pets, objects), with any people cut out of those masks;
/// - drawings on paper, and anything Vision misses, with PocketQuestKit's built-in `Segmenter`.
enum CharacterFinder {
    enum Failure: Error { case unreadablePhoto, noCharacters }

    /// Photos are analysed at this size: plenty for 32px sprites, and fast.
    static let workingSize = 1024
    /// The most characters taken from one photo.
    static let perPhoto = 6

    static func find(in cgImage: CGImage) throws -> CastPhoto {
        guard let photo = RGBAImage(cgImage: cgImage, maxSide: workingSize), let small = photo.cgImage else {
            throw Failure.unreadablePhoto
        }
        let w = photo.width, h = photo.height

        // A drawing on paper: Vision tends to lift the whole sheet, so use the paper-aware cut-out first.
        if Segmenter.isPaper(photo) {
            let drawn = Segmenter.findCharacters(in: photo, limit: perPhoto)
            if !drawn.isEmpty { return CastPhoto(photo: photo, characters: drawn) }
        }

        let handler = VNImageRequestHandler(cgImage: small, options: [:])
        let people = masks(VNGeneratePersonInstanceMaskRequest(), handler, w, h)
        var things = masks(VNGenerateForegroundInstanceMaskRequest(), handler, w, h)

        // A person is usually also one of Vision's foreground subjects: take people out of those masks, and drop
        // what's left if it was mostly the person.
        if !people.isEmpty {
            var anyPerson = [Bool](repeating: false, count: w * h)
            for m in people { for i in m.indices where m[i] { anyPerson[i] = true } }
            things = things.compactMap { m in
                var kept = m, before = 0, after = 0
                for i in m.indices where m[i] {
                    before += 1
                    if anyPerson[i] { kept[i] = false } else { after += 1 }
                }
                return after * 2 >= before ? kept : nil
            }
        }
        // One "thing" covering most of the photo is a sheet, a table or a wall, not a character.
        things.removeAll { m in m.reduce(0) { $0 + ($1 ? 1 : 0) } * 10 > w * h * 6 }

        var characters = (people + things).compactMap { Cutout.fromFullMask($0, photoWidth: w, photoHeight: h) }
        if characters.isEmpty {
            // Vision found nothing (or can't run here, like in the simulator): fall back to the built-in cut-out.
            characters = Segmenter.findCharacters(in: photo, limit: perPhoto)
        }
        // Ignore specks: keep characters at least 15% the size of the biggest, shown left to right.
        let biggest = characters.map(\.area).max() ?? 0
        characters = Array(characters.filter { Double($0.area) >= Double(biggest) * 0.15 }
            .sorted { $0.area > $1.area }.prefix(perPhoto))
        characters.sort { $0.x < $1.x }
        guard !characters.isEmpty else { throw Failure.noCharacters }
        return CastPhoto(photo: photo, characters: characters)
    }

    /// Run one instance-mask request and return one full-size mask per instance. Empty if Vision can't run it.
    private static func masks(_ request: VNImageBasedRequest, _ handler: VNImageRequestHandler, _ w: Int, _ h: Int) -> [[Bool]] {
        guard (try? handler.perform([request])) != nil,
              let observation = request.results?.first as? VNInstanceMaskObservation else { return [] }
        return observation.allInstances.compactMap { instance in
            guard let buffer = try? observation.generateScaledMaskForImage(forInstances: IndexSet(integer: instance), from: handler)
            else { return nil }
            return maskBits(buffer, width: w, height: h)
        }
    }

    /// Vision's scaled mask is a one-channel float buffer at the image's size; > 0.5 counts as character.
    private static func maskBits(_ buffer: CVPixelBuffer, width: Int, height: Int) -> [Bool] {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let bw = CVPixelBufferGetWidth(buffer), bh = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return [] }
        var out = [Bool](repeating: false, count: width * height)
        for y in 0..<height {
            let sy = min(bh - 1, y * bh / height)
            let row = base.advanced(by: sy * rowBytes).assumingMemoryBound(to: Float32.self)
            for x in 0..<width {
                out[y * width + x] = row[min(bw - 1, x * bw / width)] > 0.5
            }
        }
        return out
    }
}
