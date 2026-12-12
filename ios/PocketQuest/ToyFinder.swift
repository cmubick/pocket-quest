import CoreGraphics
import CoreVideo
import PocketQuestKit
import Vision

/// Finds each toy in a photo with Vision's subject lifting (one instance mask per toy).
enum ToyFinder {
    struct Result: Sendable {
        var photo: RGBAImage
        var toys: [ToyCutout] // left to right
    }

    enum Failure: Error { case unreadablePhoto, noToys, needsRealDevice }

    /// Photos are analysed at this size: plenty for 32px sprites, and fast.
    static let workingSize = 1024

    static func find(in cgImage: CGImage) throws -> Result {
        guard let photo = RGBAImage(cgImage: cgImage, maxSide: workingSize), let small = photo.cgImage else {
            throw Failure.unreadablePhoto
        }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: small, options: [:])
        do {
            try handler.perform([request])
        } catch {
            #if targetEnvironment(simulator)
            // The simulator can't create Vision's inference context for subject lifting (error 9).
            throw Failure.needsRealDevice
            #else
            throw error
            #endif
        }
        guard let observation = request.results?.first else { throw Failure.noToys }

        var toys = [ToyCutout]()
        for instance in observation.allInstances {
            let buffer = try observation.generateScaledMaskForImage(forInstances: IndexSet(integer: instance), from: handler)
            let full = maskBits(buffer, width: photo.width, height: photo.height)
            if let toy = ToyCutout.fromFullMask(full, photoWidth: photo.width, photoHeight: photo.height) {
                toys.append(toy)
            }
        }
        // Ignore specks: keep toys at least 15% the size of the biggest, at most 4, shown left to right.
        let biggest = toys.map(\.area).max() ?? 0
        toys = Array(toys.filter { Double($0.area) >= Double(biggest) * 0.15 }.sorted { $0.area > $1.area }.prefix(4))
        toys.sort { $0.x < $1.x }
        guard !toys.isEmpty else { throw Failure.noToys }
        return Result(photo: photo, toys: toys)
    }

    /// Vision's scaled mask is a one-channel float buffer at the image's size; > 0.5 counts as toy.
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
