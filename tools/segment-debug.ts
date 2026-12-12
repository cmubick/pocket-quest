// Dev tool: run the creature finder on real photos and write debug PNGs.
// Usage: npx tsx tools/segment-debug.ts out-dir photo1.jpg [photo2.jpg ...]
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { basename } from 'node:path';
import jpeg from 'jpeg-js';
import { PNG } from 'pngjs';
import { findCreatures, foregroundMask } from '../src/art/segment';

const [outDir, ...files] = process.argv.slice(2);
mkdirSync(outDir, { recursive: true });
for (const f of files) {
  const raw = jpeg.decode(readFileSync(f), { useTArray: true, maxMemoryUsageInMB: 1024 });
  const t0 = performance.now();
  const a = findCreatures({ width: raw.width, height: raw.height, data: new Uint8ClampedArray(raw.data.buffer) });
  const ms = (performance.now() - t0).toFixed(0);
  console.log(basename(f), `${ms}ms`, a.creatures.map((c) => c.box));
  const { width: w, height: h, data } = a.image;
  const png = new PNG({ width: w, height: h });
  const { mask } = foregroundMask(a.image);
  for (let i = 0; i < w * h; i++) {
    const k = mask[i] ? 1 : 0.25;
    png.data[i * 4] = data[i * 4] * k; png.data[i * 4 + 1] = data[i * 4 + 1] * k; png.data[i * 4 + 2] = data[i * 4 + 2] * k; png.data[i * 4 + 3] = 255;
  }
  for (const c of a.creatures) {
    for (let x = c.box.x; x < c.box.x + c.box.w; x++) for (const y of [c.box.y, c.box.y + c.box.h - 1]) png.data.set([0, 255, 0, 255], (y * w + x) * 4);
    for (let y = c.box.y; y < c.box.y + c.box.h; y++) for (const x of [c.box.x, c.box.x + c.box.w - 1]) png.data.set([0, 255, 0, 255], (y * w + x) * 4);
  }
  writeFileSync(`${outDir}/${basename(f)}.png`, PNG.sync.write(png));
}
