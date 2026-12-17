import { describe, expect, it } from 'vitest';
import { sampleArt } from '../src/art/sample-cast.ts';
import { TILE, alpha } from '../src/art/pixels.ts';
import type { Img } from '../src/core/png.ts';

function colours(img: Img): Set<string> {
  const out = new Set<string>();
  for (let i = 0; i < img.data.length; i += 4) if (img.data[i + 3]) out.add(img.data.slice(i, i + 3).join(','));
  return out;
}

describe('sample cast drawn in code', () => {
  const art = sampleArt();
  const characters = [art.hero, ...art.baddies, ...art.friends.map((f) => f.sprite)];

  it('is 64×64 tiles, with characters at most 16 colours', () => {
    for (const img of [...characters, art.item, art.goal, art.floor, art.wall]) {
      expect([img.width, img.height]).toStrictEqual([TILE, TILE]);
      expect(img.data).toHaveLength(TILE * TILE * 4);
    }
    for (const img of characters) expect(colours(img).size).toBeLessThanOrEqual(16);
  });

  it('characters have a 1 px outline: every solid pixel touching clear space is the outline colour', () => {
    for (const img of characters) {
      const edge = new Set<string>();
      for (let y = 0; y < TILE; y++) {
        for (let x = 0; x < TILE; x++) {
          if (!alpha(img, x, y)) continue;
          if (!alpha(img, x + 1, y) || !alpha(img, x - 1, y) || !alpha(img, x, y + 1) || !alpha(img, x, y - 1)) {
            const i = (y * TILE + x) * 4;
            edge.add(img.data.slice(i, i + 3).join(','));
          }
        }
      }
      expect(edge.size).toBe(1);
    }
  });

  it('floor and wall tiles are fully solid', () => {
    for (const img of [art.floor, art.wall]) {
      for (let i = 3; i < img.data.length; i += 4) expect(img.data[i]).toBe(255);
    }
  });
});
