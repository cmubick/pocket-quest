/// A built-in cut-out that needs no machine learning: learn the background from the photo's
/// edges and keep what differs. It's the fallback for when Vision finds nothing, and the main path
/// for drawings on paper, where Vision tends to lift the whole sheet. It is a port of the web
/// prototype's segmenter (spikes/web-prototype/src/art/segment.ts), plus hole filling for drawings.
public enum Segmenter {
    /// Work at this size: fast, and plenty for 32 px sprites.
    static let workSize = 256

    /// Find up to `limit` characters in `photo`, left to right, with masks at the photo's resolution.
    public static func findCharacters(in photo: RGBAImage, limit: Int = 4) -> [Cutout] {
        let small = downscale(photo, maxSide: workSize)
        let w = small.width, h = small.height
        var mask = foreground(small)
        let paper = isPaper(small)
        if paper { mask = fillHoles(mask, w, h) }

        // Group nearby blobs (a figure's limbs and body) by labelling a dilated mask.
        let grouped = morph(mask, w, h, radius: max(2, min(w, h) * 3 / 100), dilate: true)
        let (labels, count) = label(grouped, w, h)
        var areas = [Int](repeating: 0, count: count)
        var boxes = [(x0: Int, y0: Int, x1: Int, y1: Int)](repeating: (w, h, -1, -1), count: count)
        for i in 0..<(w * h) where mask[i] {
            let l = labels[i], x = i % w, y = i / w
            areas[l] += 1
            boxes[l] = (min(boxes[l].x0, x), min(boxes[l].y0, y), max(boxes[l].x1, x), max(boxes[l].y1, y))
        }
        let minArea = w * h * 4 / 1000
        var kept = (0..<count).filter { l in
            let b = boxes[l]
            let bw = b.x1 - b.x0 + 1, bh = b.y1 - b.y0 + 1
            // Drop specks, and long thin things like table edges.
            return areas[l] >= minArea && Double(bw) <= Double(w) * 0.7 && Double(bh) >= Double(h) * 0.08
        }
        kept.sort { areas[$0] > areas[$1] }
        if let biggest = kept.first { kept = kept.filter { Double(areas[$0]) >= Double(areas[biggest]) * 0.15 } }
        kept = Array(kept.prefix(limit))

        // Scale each mask back up to the photo's resolution.
        let sx = Double(w) / Double(photo.width), sy = Double(h) / Double(photo.height)
        var out = [Cutout]()
        for l in kept {
            var full = [Bool](repeating: false, count: photo.width * photo.height)
            for y in 0..<photo.height {
                let yy = min(h - 1, Int(Double(y) * sy))
                for x in 0..<photo.width {
                    let i = yy * w + min(w - 1, Int(Double(x) * sx))
                    full[y * photo.width + x] = mask[i] && labels[i] == l
                }
            }
            if let c = Cutout.fromFullMask(full, photoWidth: photo.width, photoHeight: photo.height) { out.append(c) }
        }
        return out.sorted { $0.x < $1.x }
    }

    /// True when the background looks like paper: bright and nearly colourless.
    public static func isPaper(_ img: RGBAImage) -> Bool {
        let px = borderPixels(img, band: max(2, min(img.width, img.height) / 20))
        guard !px.isEmpty else { return false }
        let n = Double(px.count)
        let avg = RGB(px.reduce(0) { $0 + $1.r } / n, px.reduce(0) { $0 + $1.g } / n, px.reduce(0) { $0 + $1.b } / n)
        return avg.luminance > 160 && avg.saturation < 0.2
    }

    // MARK: - Steps

    static func downscale(_ src: RGBAImage, maxSide: Int) -> RGBAImage {
        let scale = min(1, Double(maxSide) / Double(max(src.width, src.height)))
        let w = max(1, Int((Double(src.width) * scale).rounded())), h = max(1, Int((Double(src.height) * scale).rounded()))
        var out = RGBAImage(width: w, height: h)
        for y in 0..<h {
            let y0 = Int(Double(y) / scale), y1 = max(y0 + 1, min(src.height, Int(Double(y + 1) / scale)))
            for x in 0..<w {
                let x0 = Int(Double(x) / scale), x1 = max(x0 + 1, min(src.width, Int(Double(x + 1) / scale)))
                var r = 0.0, g = 0.0, b = 0.0, n = 0.0
                for yy in y0..<min(y1, src.height) {
                    for xx in x0..<min(x1, src.width) {
                        let c = src.color(x: xx, y: yy)
                        r += c.r; g += c.g; b += c.b; n += 1
                    }
                }
                out.set(x: x, y: y, RGB(r / n, g / n, b / n))
            }
        }
        return out
    }

    /// Chroma first, then brightness asymmetrically: brighter than the background is a strong sign
    /// of a subject, darker is weak (shadows). Pen lines on paper are much darker, so on paper
    /// darkness counts fully.
    static func colorDist(_ p: RGB, _ c: RGB, paper: Bool) -> Double {
        let s1 = p.r + p.g + p.b + 1, s2 = c.r + c.g + c.b + 1
        let dr = p.r / s1 - c.r / s2, dg = p.g / s1 - c.g / s2
        let dl = (s1 - s2) / 765
        let darkWeight = paper ? 1.8 : 0.5
        return (dr * dr + dg * dg).squareRoot() * 4 + (dl > 0 ? dl * 1.8 : -dl * darkWeight)
    }

    static func borderPixels(_ img: RGBAImage, band: Int) -> [RGB] {
        var out = [RGB]()
        for y in 0..<img.height {
            for x in 0..<img.width where x < band || x >= img.width - band || y < band || y >= img.height - band {
                out.append(img.color(x: x, y: y))
            }
        }
        return out
    }

    /// Per row, a few background colours from that row's left and right edges.
    static func rowBackground(_ img: RGBAImage, band: Int) -> [[RGB]] {
        let smooth = max(1, img.height / 50)
        return (0..<img.height).map { y in
            var px = [RGB]()
            for yy in max(0, y - smooth)...min(img.height - 1, y + smooth) {
                for x in 0..<band {
                    px.append(img.color(x: x, y: yy))
                    px.append(img.color(x: img.width - 1 - x, y: yy))
                }
            }
            px.sort { $0.r + $0.g + $0.b < $1.r + $1.g + $1.b }
            return [0.1, 0.35, 0.6, 0.9].map { px[Int($0 * Double(px.count - 1))] }
        }
    }

    static func otsu(_ values: [Double], bins: Int = 128) -> Double {
        let mx = values.max() ?? 0
        guard mx > 0 else { return 1 }
        var hist = [Double](repeating: 0, count: bins)
        for v in values { hist[min(bins - 1, Int(v / mx * Double(bins)))] += 1 }
        let total = Double(values.count)
        var sum = 0.0
        for i in 0..<bins { sum += Double(i) * hist[i] }
        var sumB = 0.0, wB = 0.0, best = 0, bestVar = -1.0
        for i in 0..<bins {
            wB += hist[i]
            if wB == 0 { continue }
            let wF = total - wB
            if wF == 0 { break }
            sumB += Double(i) * hist[i]
            let mB = sumB / wB, mF = (sum - sumB) / wF
            let v = wB * wF * (mB - mF) * (mB - mF)
            if v > bestVar { bestVar = v; best = i }
        }
        return (Double(best) + 0.5) / Double(bins) * mx
    }

    static func foreground(_ img: RGBAImage) -> [Bool] {
        let w = img.width, h = img.height
        let band = max(2, min(w, h) / 20)
        let paper = isPaper(img)
        let global = kmeans(borderPixels(img, band: band), k: 6)
        let rows = rowBackground(img, band: band)
        var weak = [Double](repeating: 0, count: w * h)
        var strong = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let p = img.color(x: x, y: y)
                weak[y * w + x] = rows[y].map { colorDist(p, $0, paper: paper) }.min()!
                strong[y * w + x] = global.map { colorDist(p, $0, paper: paper) }.min()! > 0.4
            }
        }
        // Otsu splits subject from background well but overshoots on low-contrast parts, so cap it.
        let t = min(max(otsu(weak), 0.2), 0.28)
        var mask = weak.map { $0 > t }
        if paper {
            // Pen lines are only a pixel or two wide at this size: never erode them, just close small gaps so
            // outlines stay closed for hole filling. Specks are dropped later by size.
            mask = morph(morph(mask, w, h, radius: 1, dilate: true), w, h, radius: 1, dilate: false)
        } else {
            mask = morph(morph(mask, w, h, radius: 1, dilate: false), w, h, radius: 1, dilate: true) // remove speckle
            mask = morph(morph(mask, w, h, radius: 1, dilate: true), w, h, radius: 1, dilate: false) // fill pinholes
        }
        // Keep a blob only if it has clearly-not-background pixels (drops bright wood grain, paper texture).
        let (labels, count) = label(mask, w, h)
        var strongCount = [Int](repeating: 0, count: count)
        for i in 0..<(w * h) where mask[i] && strong[i] { strongCount[labels[i]] += 1 }
        for i in 0..<(w * h) where mask[i] && strongCount[labels[i]] < 4 { mask[i] = false }
        return mask
    }

    /// Fill enclosed holes: anything the background can't reach from the border is part of the subject.
    /// Drawings are mostly outlines with paper-coloured insides, so this turns lines into whole characters.
    static func fillHoles(_ mask: [Bool], _ w: Int, _ h: Int) -> [Bool] {
        var outside = [Bool](repeating: false, count: w * h)
        var stack = [Int]()
        for x in 0..<w { stack.append(x); stack.append((h - 1) * w + x) }
        for y in 0..<h { stack.append(y * w); stack.append(y * w + w - 1) }
        while let p = stack.popLast() {
            if mask[p] || outside[p] { continue }
            outside[p] = true
            let x = p % w, y = p / w
            if x > 0 { stack.append(p - 1) }
            if x < w - 1 { stack.append(p + 1) }
            if y > 0 { stack.append(p - w) }
            if y < h - 1 { stack.append(p + w) }
        }
        return outside.map { !$0 }
    }

    static func morph(_ mask: [Bool], _ w: Int, _ h: Int, radius r: Int, dilate: Bool) -> [Bool] {
        var tmp = [Bool](repeating: false, count: mask.count)
        var out = [Bool](repeating: false, count: mask.count)
        for y in 0..<h {
            for x in 0..<w {
                var hit = !dilate
                for k in -r...r {
                    let xx = x + k
                    let v = xx >= 0 && xx < w ? mask[y * w + xx] : false
                    if v == dilate { hit = dilate; break }
                }
                tmp[y * w + x] = hit
            }
        }
        for y in 0..<h {
            for x in 0..<w {
                var hit = !dilate
                for k in -r...r {
                    let yy = y + k
                    let v = yy >= 0 && yy < h ? tmp[yy * w + x] : false
                    if v == dilate { hit = dilate; break }
                }
                out[y * w + x] = hit
            }
        }
        return out
    }

    static func label(_ mask: [Bool], _ w: Int, _ h: Int) -> (labels: [Int], count: Int) {
        var labels = [Int](repeating: -1, count: mask.count)
        var count = 0
        var stack = [Int]()
        for i in 0..<mask.count where mask[i] && labels[i] == -1 {
            labels[i] = count
            stack.append(i)
            while let p = stack.popLast() {
                let x = p % w, y = p / w
                for q in [x > 0 ? p - 1 : -1, x < w - 1 ? p + 1 : -1, y > 0 ? p - w : -1, y < h - 1 ? p + w : -1]
                where q >= 0 && mask[q] && labels[q] == -1 {
                    labels[q] = count
                    stack.append(q)
                }
            }
            count += 1
        }
        return (labels, count)
    }
}
