// PNG writer for RGBA sprites, with no dependencies. The image data uses stored deflate blocks:
// sprites are tiny, and every PNG reader handles them. Reading PNGs is left to the browser.
import { crc32 } from './zip.ts';

export interface Img {
  width: number;
  height: number;
  /** RGBA, row by row. */
  data: Uint8ClampedArray;
}

function adler32(d: Uint8Array): number {
  let a = 1, b = 0;
  for (const x of d) {
    a = (a + x) % 65521;
    b = (b + a) % 65521;
  }
  return ((b << 16) | a) >>> 0;
}

function be32(v: number): number[] {
  return [(v >>> 24) & 0xff, (v >>> 16) & 0xff, (v >>> 8) & 0xff, v & 0xff];
}

function chunk(type: string, body: Uint8Array): number[] {
  const tb = new TextEncoder().encode(type);
  const both = new Uint8Array(tb.length + body.length);
  both.set(tb);
  both.set(body, tb.length);
  return [...be32(body.length), ...both, ...be32(crc32(both))];
}

export function encodePNG(img: Img): Uint8Array {
  const { width, height, data } = img;
  const raw = new Uint8Array(height * (width * 4 + 1));
  for (let y = 0; y < height; y++) {
    raw[y * (width * 4 + 1)] = 0; // filter: none
    raw.set(data.subarray(y * width * 4, (y + 1) * width * 4), y * (width * 4 + 1) + 1);
  }
  const z: number[] = [0x78, 0x01];
  for (let i = 0; i < raw.length || i === 0; i += 65535) {
    const block = raw.subarray(i, i + 65535);
    const last = i + 65535 >= raw.length ? 1 : 0;
    z.push(last, block.length & 0xff, block.length >>> 8, ~block.length & 0xff, (~block.length >>> 8) & 0xff);
    for (const x of block) z.push(x);
  }
  z.push(...be32(adler32(raw)));
  const ihdr = new Uint8Array([...be32(width), ...be32(height), 8, 6, 0, 0, 0]);
  return Uint8Array.from([
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
    ...chunk('IHDR', ihdr),
    ...chunk('IDAT', Uint8Array.from(z)),
    ...chunk('IEND', new Uint8Array(0)),
  ]);
}
