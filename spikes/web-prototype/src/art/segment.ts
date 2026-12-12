/**
 * Find the toys in a photo. Pure functions over ImageData-shaped objects so
 * they run in the browser and in tests alike.
 *
 * Idea: the edges of a toy photo are almost always background (table, wall,
 * floor). Learn those colours, mark every pixel that looks different, clean up
 * the mask, and group nearby blobs into "creatures".
 */
import { type RGB, kmeans } from './palette';

export interface Img {
  width: number;
  height: number;
  data: Uint8ClampedArray; // RGBA
}

export interface Box { x: number; y: number; w: number; h: number }

export interface Creature {
  box: Box; // in the coordinates of the analysed image
  mask: Uint8Array; // box.w * box.h, 1 = creature pixel
  area: number;
}

export interface Analysis {
  image: Img; // the downscaled working image
  creatures: Creature[]; // sorted left → right
  background: RGB[]; // learned background colours
}

/** Box-filter downscale so the longest side is at most `max`. */
export function downscale(src: Img, max: number): Img {
  const scale = Math.min(1, max / Math.max(src.width, src.height));
  const w = Math.max(1, Math.round(src.width * scale));
  const h = Math.max(1, Math.round(src.height * scale));
  const out = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++) {
    const y0 = Math.floor(y / scale), y1 = Math.max(y0 + 1, Math.floor((y + 1) / scale));
    for (let x = 0; x < w; x++) {
      const x0 = Math.floor(x / scale), x1 = Math.max(x0 + 1, Math.floor((x + 1) / scale));
      let r = 0, g = 0, b = 0, a = 0, n = 0;
      for (let yy = y0; yy < Math.min(y1, src.height); yy++) {
        for (let xx = x0; xx < Math.min(x1, src.width); xx++) {
          const i = (yy * src.width + xx) * 4;
          r += src.data[i]; g += src.data[i + 1]; b += src.data[i + 2]; a += src.data[i + 3]; n++;
        }
      }
      const o = (y * w + x) * 4;
      out[o] = r / n; out[o + 1] = g / n; out[o + 2] = b / n; out[o + 3] = a / n;
    }
  }
  return { width: w, height: h, data: out };
}

/** Colour difference tuned for toy photos: chroma first, then brightness asymmetrically. */
export function colorDist(r: number, g: number, b: number, c: RGB): number {
  const s1 = r + g + b + 1, s2 = c[0] + c[1] + c[2] + 1;
  const dr = r / s1 - c[0] / s2, dg = g / s1 - c[1] / s2; // chromaticity
  const dl = (s1 - s2) / 765; // brightness
  // Brighter than the background is a strong signal (bright plastic on wood);
  // darker is weak, because shadows are darker background.
  return Math.sqrt(dr * dr + dg * dg) * 4 + (dl > 0 ? dl * 1.8 : -dl * 0.5);
}

function borderPixels(img: Img, band: number): RGB[] {
  const out: RGB[] = [];
  const { width: w, height: h, data } = img;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (x >= band && x < w - band && y >= band && y < h - band) continue;
      const i = (y * w + x) * 4;
      out.push([data[i], data[i + 1], data[i + 2]]);
    }
  }
  return out;
}

/** Otsu threshold over values in [0, max]. */
export function otsu(values: Float32Array, bins = 128): number {
  let max = 0;
  for (const v of values) if (v > max) max = v;
  if (max === 0) return 1;
  const hist = new Float64Array(bins);
  for (const v of values) hist[Math.min(bins - 1, Math.floor((v / max) * bins))]++;
  const total = values.length;
  let sum = 0;
  for (let i = 0; i < bins; i++) sum += i * hist[i];
  let sumB = 0, wB = 0, best = 0, bestVar = -1;
  for (let i = 0; i < bins; i++) {
    wB += hist[i];
    if (!wB) continue;
    const wF = total - wB;
    if (!wF) break;
    sumB += i * hist[i];
    const mB = sumB / wB, mF = (sum - sumB) / wF;
    const v = wB * wF * (mB - mF) ** 2;
    if (v > bestVar) { bestVar = v; best = i; }
  }
  return ((best + 0.5) / bins) * max;
}

function morph(mask: Uint8Array, w: number, h: number, r: number, dilate: boolean): Uint8Array<ArrayBuffer> {
  // Separable square structuring element.
  const tmp = new Uint8Array(mask.length);
  const out = new Uint8Array(mask.length);
  const want = dilate ? 1 : 0;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let hit = !dilate ? 1 : 0;
      for (let k = -r; k <= r; k++) {
        const xx = x + k;
        const v = xx < 0 || xx >= w ? 0 : mask[y * w + xx];
        if (v === want) { hit = want; break; }
      }
      tmp[y * w + x] = hit;
    }
  }
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let hit = !dilate ? 1 : 0;
      for (let k = -r; k <= r; k++) {
        const yy = y + k;
        const v = yy < 0 || yy >= h ? 0 : tmp[yy * w + x];
        if (v === want) { hit = want; break; }
      }
      out[y * w + x] = hit;
    }
  }
  return out;
}

function label(mask: Uint8Array, w: number, h: number): { labels: Int32Array; count: number } {
  const labels = new Int32Array(mask.length).fill(-1);
  let count = 0;
  const stack: number[] = [];
  for (let i = 0; i < mask.length; i++) {
    if (!mask[i] || labels[i] !== -1) continue;
    labels[i] = count;
    stack.push(i);
    while (stack.length) {
      const p = stack.pop()!;
      const x = p % w, y = (p - x) / w;
      const n = [x > 0 ? p - 1 : -1, x < w - 1 ? p + 1 : -1, y > 0 ? p - w : -1, y < h - 1 ? p + w : -1];
      for (const q of n) {
        if (q >= 0 && mask[q] && labels[q] === -1) { labels[q] = count; stack.push(q); }
      }
    }
    count++;
  }
  return { labels, count };
}

/**
 * Background colours per row, taken from the left and right edges. Lighting in
 * a phone photo changes mostly top → bottom (wall vs. shiny table), so a row's
 * own edges predict its background far better than one global model: bright
 * orange plastic and a sunlit table can be the same colour, but not on the same row.
 */
export function rowBackground(img: Img, band: number): RGB[][] {
  const { width: w, height: h, data } = img;
  const rows: RGB[][] = [];
  const smooth = Math.max(1, Math.round(h * 0.02));
  for (let y = 0; y < h; y++) {
    const px: RGB[] = [];
    for (let yy = Math.max(0, y - smooth); yy <= Math.min(h - 1, y + smooth); yy++) {
      for (let x = 0; x < band; x++) {
        for (const xx of [x, w - 1 - x]) {
          const i = (yy * w + xx) * 4;
          px.push([data[i], data[i + 1], data[i + 2]]);
        }
      }
    }
    px.sort((a, b) => a[0] + a[1] + a[2] - (b[0] + b[1] + b[2]));
    rows.push([0.1, 0.35, 0.6, 0.9].map((q) => px[Math.floor(q * (px.length - 1))]));
  }
  return rows;
}

export function foregroundMask(img: Img): { mask: Uint8Array; background: RGB[] } {
  const { width: w, height: h, data } = img;
  const band = Math.max(2, Math.round(Math.min(w, h) * 0.05));
  const background = kmeans(borderPixels(img, band), 6);
  const rows = rowBackground(img, band);
  // weak = differs from its own row's edges; strong = also unlike any edge colour in the whole photo.
  const weak = new Float32Array(w * h);
  const strong = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) {
    const r = data[i * 4], g = data[i * 4 + 1], b = data[i * 4 + 2];
    let d = Infinity;
    for (const c of rows[Math.floor(i / w)]) d = Math.min(d, colorDist(r, g, b, c));
    weak[i] = d;
    let gd = Infinity;
    for (const c of background) gd = Math.min(gd, colorDist(r, g, b, c));
    strong[i] = gd > 0.4 ? 1 : 0;
  }
  // Otsu splits gray-vs-wood well but overshoots on low-contrast parts (orange on wood), so cap it.
  const t = Math.min(Math.max(otsu(weak), 0.2), 0.28);
  let mask: Uint8Array<ArrayBuffer> = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) mask[i] = weak[i] > t ? 1 : 0;
  mask = morph(morph(mask, w, h, 1, false), w, h, 1, true); // open: remove speckle
  mask = morph(morph(mask, w, h, 1, true), w, h, 1, false); // close: fill pinholes
  // Hysteresis: keep a blob only if it touches clearly-not-background pixels.
  // Bright wood grain is "weak" everywhere; a toy has at least some strong parts.
  const { labels, count } = label(mask, w, h);
  const strongCount = new Int32Array(count);
  for (let i = 0; i < w * h; i++) if (mask[i] && strong[i]) strongCount[labels[i]]++;
  for (let i = 0; i < w * h; i++) if (mask[i] && strongCount[labels[i]] < 4) mask[i] = 0;
  return { mask, background };
}

/** Find the separate toys in a photo. */
export function findCreatures(src: Img, workSize = 240): Analysis {
  const image = downscale(src, workSize);
  const { width: w, height: h } = image;
  const { mask, background } = foregroundMask(image);

  // Group nearby blobs (a robot's legs and body) by labelling a dilated mask.
  const groupR = Math.max(2, Math.round(Math.min(w, h) * 0.03));
  const grouped = morph(mask, w, h, groupR, true);
  const { labels, count } = label(grouped, w, h);

  const boxes = Array.from({ length: count }, () => ({ x0: w, y0: h, x1: -1, y1: -1, area: 0 }));
  for (let i = 0; i < mask.length; i++) {
    if (!mask[i]) continue;
    const b = boxes[labels[i]];
    const x = i % w, y = (i - x) / w;
    b.x0 = Math.min(b.x0, x); b.y0 = Math.min(b.y0, y);
    b.x1 = Math.max(b.x1, x); b.y1 = Math.max(b.y1, y);
    b.area++;
  }

  const minArea = w * h * 0.004;
  const creatures: Creature[] = [];
  boxes.forEach((b, id) => {
    if (b.area < minArea) return;
    const bw = b.x1 - b.x0 + 1, bh = b.y1 - b.y0 + 1;
    if (bw > w * 0.7 || bh < h * 0.08) return; // long thin things: table edges, horizon lines
    const m = new Uint8Array(bw * bh);
    for (let y = 0; y < bh; y++) {
      for (let x = 0; x < bw; x++) {
        const i = (y + b.y0) * w + (x + b.x0);
        m[y * bw + x] = mask[i] && labels[i] === id ? 1 : 0;
      }
    }
    creatures.push({ box: { x: b.x0, y: b.y0, w: bw, h: bh }, mask: m, area: b.area });
  });
  // Keep the biggest few, presented left → right.
  creatures.sort((a, b) => b.area - a.area);
  const kept = creatures.slice(0, 4).filter((c) => c.area >= creatures[0].area * 0.15);
  kept.sort((a, b) => a.box.x - b.box.x);
  return { image, creatures: kept, background };
}
