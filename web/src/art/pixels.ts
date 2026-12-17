// Tiny drawing helpers for sprites made in code. Pure: they work on plain RGBA arrays, in Node or the browser.
import type { Img } from '../core/png.ts';

export const TILE = 64;
export type RGB = readonly [number, number, number];

export function blank(width = TILE, height = TILE): Img {
  return { width, height, data: new Uint8ClampedArray(width * height * 4) };
}

export function set(img: Img, x: number, y: number, c: RGB, a = 255): void {
  x = Math.round(x);
  y = Math.round(y);
  if (x < 0 || y < 0 || x >= img.width || y >= img.height) return;
  const i = (y * img.width + x) * 4;
  img.data[i] = c[0];
  img.data[i + 1] = c[1];
  img.data[i + 2] = c[2];
  img.data[i + 3] = a;
}

export function alpha(img: Img, x: number, y: number): number {
  if (x < 0 || y < 0 || x >= img.width || y >= img.height) return 0;
  return img.data[(y * img.width + x) * 4 + 3];
}

export function rect(img: Img, x0: number, y0: number, w: number, h: number, c: RGB): void {
  for (let y = y0; y < y0 + h; y++) for (let x = x0; x < x0 + w; x++) set(img, x, y, c);
}

export function ellipse(img: Img, cx: number, cy: number, rx: number, ry: number, c: RGB): void {
  for (let y = Math.floor(cy - ry); y <= Math.ceil(cy + ry); y++) {
    for (let x = Math.floor(cx - rx); x <= Math.ceil(cx + rx); x++) {
      const dx = (x + 0.5 - cx) / rx, dy = (y + 0.5 - cy) / ry;
      if (dx * dx + dy * dy <= 1) set(img, x, y, c);
    }
  }
}

export function triangle(img: Img, ax: number, ay: number, bx: number, by: number, cx: number, cy: number, c: RGB): void {
  const minX = Math.floor(Math.min(ax, bx, cx)), maxX = Math.ceil(Math.max(ax, bx, cx));
  const minY = Math.floor(Math.min(ay, by, cy)), maxY = Math.ceil(Math.max(ay, by, cy));
  const side = (px: number, py: number, x1: number, y1: number, x2: number, y2: number) =>
    (px - x2) * (y1 - y2) - (x1 - x2) * (py - y2);
  for (let y = minY; y <= maxY; y++) {
    for (let x = minX; x <= maxX; x++) {
      const px = x + 0.5, py = y + 0.5;
      const d1 = side(px, py, ax, ay, bx, by), d2 = side(px, py, bx, by, cx, cy), d3 = side(px, py, cx, cy, ax, ay);
      const neg = d1 < 0 || d2 < 0 || d3 < 0, pos = d1 > 0 || d2 > 0 || d3 > 0;
      if (!(neg && pos)) set(img, x, y, c);
    }
  }
}

/** Art pipeline step 7: every transparent pixel next to a solid one becomes the darkest colour × 0.45. */
export function outline(img: Img): Img {
  let darkest: RGB = [255, 255, 255];
  let best = Infinity;
  for (let i = 0; i < img.data.length; i += 4) {
    if (!img.data[i + 3]) continue;
    const l = img.data[i] * 0.299 + img.data[i + 1] * 0.587 + img.data[i + 2] * 0.114;
    if (l < best) {
      best = l;
      darkest = [img.data[i], img.data[i + 1], img.data[i + 2]];
    }
  }
  const line: RGB = [darkest[0] * 0.45, darkest[1] * 0.45, darkest[2] * 0.45];
  const out: Img = { ...img, data: new Uint8ClampedArray(img.data) };
  for (let y = 0; y < img.height; y++) {
    for (let x = 0; x < img.width; x++) {
      if (alpha(img, x, y)) continue;
      if (alpha(img, x + 1, y) || alpha(img, x - 1, y) || alpha(img, x, y + 1) || alpha(img, x, y - 1)) set(out, x, y, line);
    }
  }
  return out;
}

export function mirrored(img: Img): Img {
  const out = blank(img.width, img.height);
  for (let y = 0; y < img.height; y++) {
    for (let x = 0; x < img.width; x++) {
      const s = (y * img.width + x) * 4, d = (y * img.width + (img.width - 1 - x)) * 4;
      out.data.set(img.data.subarray(s, s + 4), d);
    }
  }
  return out;
}

/** Paint a 12×12 template (one character per pixel, '.' clear) at 5× in the middle of a tile. */
export function template(rows: readonly string[], colours: Record<string, RGB>): Img {
  const img = blank();
  const off = (TILE - 60) / 2;
  rows.forEach((row, y) =>
    [...row].forEach((ch, x) => {
      const c = colours[ch];
      if (c) rect(img, off + x * 5, off + y * 5, 5, 5, c);
    }),
  );
  return img;
}
