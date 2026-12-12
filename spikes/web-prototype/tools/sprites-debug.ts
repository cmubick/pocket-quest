// Dev tool: build a sprite sheet from a photo and write it as a PNG (scaled 4x).
// Usage: npx tsx tools/sprites-debug.ts out.png photo.jpg [heroIndex]
import { readFileSync, writeFileSync } from 'node:fs';
import jpeg from 'jpeg-js';
import { PNG } from 'pngjs';
import { findCreatures } from '../src/art/segment';
import { buildSpriteSheet, TILE } from '../src/art/sprites';

const [out, file, hero = '0'] = process.argv.slice(2);
const raw = jpeg.decode(readFileSync(file), { useTArray: true, maxMemoryUsageInMB: 1024 });
const a = findCreatures({ width: raw.width, height: raw.height, data: new Uint8ClampedArray(raw.data.buffer) });
const sheet = buildSpriteSheet(a, Number(hero));
const names = Object.keys(sheet) as (keyof typeof sheet)[];
const S = 4;
const png = new PNG({ width: names.length * (TILE + 2) * S, height: TILE * S });
png.data.fill(40);
names.forEach((n, k) => {
  const img = sheet[n];
  for (let y = 0; y < TILE * S; y++) for (let x = 0; x < TILE * S; x++) {
    const i = (Math.floor(y / S) * TILE + Math.floor(x / S)) * 4;
    const o = (y * png.width + k * (TILE + 2) * S + x) * 4;
    if (img.data[i + 3]) png.data.set(img.data.subarray(i, i + 4), o); else png.data.set([60, 60, 70, 255], o);
  }
});
writeFileSync(out, PNG.sync.write(png));
console.log('wrote', out, names.join(','));
