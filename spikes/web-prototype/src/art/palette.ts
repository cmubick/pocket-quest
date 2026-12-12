export type RGB = [number, number, number];

const dist2 = (a: RGB, b: RGB) => (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2;

/** Simple deterministic k-means. Returns k colors sorted dark → light. */
export function kmeans(pixels: RGB[], k = 6, iterations = 12): RGB[] {
  if (pixels.length === 0) return defaultPalette();
  // Seed centroids spread through the luminance-sorted pixels (deterministic).
  const sorted = [...pixels].sort((a, b) => luminance(a) - luminance(b));
  let centroids: RGB[] = Array.from({ length: k }, (_, i) => sorted[Math.floor(((i + 0.5) / k) * sorted.length)]);
  for (let it = 0; it < iterations; it++) {
    const sums = centroids.map(() => [0, 0, 0, 0]);
    for (const p of pixels) {
      let best = 0;
      let bestD = Infinity;
      for (let j = 0; j < centroids.length; j++) {
        const d = dist2(p, centroids[j]);
        if (d < bestD) { bestD = d; best = j; }
      }
      const s = sums[best];
      s[0] += p[0]; s[1] += p[1]; s[2] += p[2]; s[3]++;
    }
    centroids = centroids.map((c, j) => {
      const s = sums[j];
      return s[3] ? [Math.round(s[0] / s[3]), Math.round(s[1] / s[3]), Math.round(s[2] / s[3])] : c;
    });
  }
  return centroids.sort((a, b) => luminance(a) - luminance(b));
}

export function luminance([r, g, b]: RGB): number {
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

export function saturation([r, g, b]: RGB): number {
  const max = Math.max(r, g, b), min = Math.min(r, g, b);
  return max === 0 ? 0 : (max - min) / max;
}

export function defaultPalette(): RGB[] {
  return [[26, 28, 44], [93, 39, 93], [177, 62, 83], [239, 125, 87], [255, 205, 117], [244, 244, 244]];
}

/** Named roles the sprite templates draw with. */
export interface Theme {
  outline: RGB;
  dark: RGB;
  mid: RGB;
  light: RGB;
  accent: RGB;
  highlight: RGB;
  floor: RGB;
  wall: RGB;
}

export function shade([r, g, b]: RGB, f: number): RGB {
  const c = (v: number) => Math.max(0, Math.min(255, Math.round(v * f)));
  return [c(r), c(g), c(b)];
}

export function mix(a: RGB, b: RGB, t: number): RGB {
  return [0, 1, 2].map((i) => Math.round(a[i] + (b[i] - a[i]) * t)) as RGB;
}
