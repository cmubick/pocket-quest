import { describe, expect, it } from 'vitest';
import { findCreatures, type Img } from '../src/art/segment';

/** A fake toy photo: noisy wood-coloured background with two gray "toys". */
function fakePhoto(): Img {
  const w = 400, h = 300;
  const data = new Uint8ClampedArray(w * h * 4);
  let s = 1;
  const noise = () => ((s = (s * 16807) % 2147483647) / 2147483647 - 0.5) * 30;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const i = (y * w + x) * 4;
      const grain = Math.sin(x / 7) * 12;
      let c = [160 + grain + noise(), 70 + grain / 2 + noise() / 2, 30 + noise() / 3];
      const inToyA = x > 60 && x < 140 && y > 80 && y < 240;
      const inToyB = x > 250 && x < 330 && y > 110 && y < 240;
      if (inToyA || inToyB) c = [140 + noise(), 140 + noise(), 145 + noise()];
      data.set([c[0], c[1], c[2], 255], i);
    }
  }
  return { width: w, height: h, data };
}

describe('findCreatures', () => {
  it('finds both toys, left to right, and ignores the background', () => {
    const a = findCreatures(fakePhoto());
    expect(a.creatures).toHaveLength(2);
    const scale = a.image.width / 400;
    const [left, right] = a.creatures.map((c) => c.box);
    expect(left.x / scale).toBeGreaterThan(50);
    expect((left.x + left.w) / scale).toBeLessThan(150);
    expect(right.x / scale).toBeGreaterThan(240);
    expect(right.h / scale).toBeGreaterThan(110);
  });
});
