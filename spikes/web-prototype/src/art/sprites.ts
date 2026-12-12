/**
 * Turn a photo analysis into game art. Everything here works on plain RGBA
 * buffers (Img) so the same code runs in the browser and in Node tools/tests.
 */
import { type RGB, type Theme, kmeans, luminance, saturation, mix, shade } from './palette';
import type { Analysis, Creature, Img } from './segment';

export const TILE = 32;

export type SpriteName = 'hero' | 'enemy' | 'item' | 'goal' | 'floor' | 'wall';
export type SpriteSheet = Record<SpriteName, Img>;

function blank(w: number, h: number): Img {
  return { width: w, height: h, data: new Uint8ClampedArray(w * h * 4) };
}

function put(img: Img, x: number, y: number, c: RGB, a = 255) {
  const i = (y * img.width + x) * 4;
  img.data[i] = c[0]; img.data[i + 1] = c[1]; img.data[i + 2] = c[2]; img.data[i + 3] = a;
}

function nearest(p: RGB, palette: RGB[]): RGB {
  let best = palette[0], bd = Infinity;
  for (const c of palette) {
    const d = (p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2 + (p[2] - c[2]) ** 2;
    if (d < bd) { bd = d; best = c; }
  }
  return best;
}

/**
 * Punch up colours: phone photos are flatter than pixel art. Near-grays are
 * pushed to true gray (indoor light makes gray plastic look brown), real
 * colours get more saturated, and contrast goes up a little.
 */
function punch([r, g, b]: RGB): RGB {
  const l = (r + g + b) / 3;
  const s = saturation([r, g, b]);
  const k = s < 0.3 ? 0.25 : 1.3;
  const c = (v: number) => Math.max(0, Math.min(255, Math.round(l + (v - l) * k + (l - 128) * 0.2)));
  return [c(r), c(g), c(b)];
}

export function creaturePixels(a: Analysis, c: Creature): RGB[] {
  const out: RGB[] = [];
  for (let y = 0; y < c.box.h; y++) {
    for (let x = 0; x < c.box.w; x++) {
      if (!c.mask[y * c.box.w + x]) continue;
      const i = ((y + c.box.y) * a.image.width + x + c.box.x) * 4;
      out.push([a.image.data[i], a.image.data[i + 1], a.image.data[i + 2]]);
    }
  }
  return out;
}

/**
 * Shrink a cut-out creature into a TILE×TILE pixel sprite: average each cell
 * over creature pixels only, snap to a small palette, add a dark outline.
 */
export function creatureSprite(a: Analysis, c: Creature, flip = false): Img {
  const pad = 1;
  const inner = TILE - pad * 2;
  const scale = inner / Math.max(c.box.w, c.box.h);
  const sw = Math.max(1, Math.round(c.box.w * scale));
  const sh = Math.max(1, Math.round(c.box.h * scale));
  const ox = pad + Math.floor((inner - sw) / 2);
  const oy = pad + (inner - sh); // stand on the bottom of the tile
  const palette = kmeans(creaturePixels(a, c).map(punch), 10);
  const outline = shade(palette[0], 0.45);
  const out = blank(TILE, TILE);
  for (let y = 0; y < sh; y++) {
    for (let x = 0; x < sw; x++) {
      const x0 = Math.floor(x / scale), x1 = Math.max(x0 + 1, Math.floor((x + 1) / scale));
      const y0 = Math.floor(y / scale), y1 = Math.max(y0 + 1, Math.floor((y + 1) / scale));
      let r = 0, g = 0, b = 0, n = 0, tot = 0;
      for (let yy = y0; yy < Math.min(y1, c.box.h); yy++) {
        for (let xx = x0; xx < Math.min(x1, c.box.w); xx++) {
          tot++;
          if (!c.mask[yy * c.box.w + xx]) continue;
          const i = ((yy + c.box.y) * a.image.width + xx + c.box.x) * 4;
          r += a.image.data[i]; g += a.image.data[i + 1]; b += a.image.data[i + 2]; n++;
        }
      }
      if (!tot || n / tot < 0.35) continue;
      const col = nearest(punch([r / n, g / n, b / n]), palette);
      put(out, flip ? TILE - 1 - (ox + x) : ox + x, oy + y, col);
    }
  }
  // 1px outline around the silhouette.
  const solid = (x: number, y: number) => x >= 0 && y >= 0 && x < TILE && y < TILE && out.data[(y * TILE + x) * 4 + 3] > 0;
  const edge: [number, number][] = [];
  for (let y = 0; y < TILE; y++) {
    for (let x = 0; x < TILE; x++) {
      if (!solid(x, y) && (solid(x - 1, y) || solid(x + 1, y) || solid(x, y - 1) || solid(x, y + 1))) edge.push([x, y]);
    }
  }
  for (const [x, y] of edge) put(out, x, y, outline);
  return out;
}

/** Background colours from the photo's top half (wall) and bottom strip (table/floor). */
function bandTexture(a: Analysis, y0f: number, y1f: number, palette: RGB[], seed: number): Img {
  const { image } = a;
  const out = blank(TILE, TILE);
  const y0 = Math.floor(image.height * y0f), y1 = Math.floor(image.height * y1f);
  const bandW = Math.min(image.width, (y1 - y0) * 2);
  const sx = (seed * 37) % Math.max(1, image.width - bandW);
  for (let y = 0; y < TILE; y++) {
    for (let x = 0; x < TILE; x++) {
      const px = Math.min(image.width - 1, sx + Math.floor((x / TILE) * bandW));
      const py = Math.min(image.height - 1, y0 + Math.floor((y / TILE) * (y1 - y0)));
      const i = (py * image.width + px) * 4;
      put(out, x, y, nearest([image.data[i], image.data[i + 1], image.data[i + 2]], palette));
    }
  }
  return out;
}

/** Item / exit icons are drawn from templates, coloured with the toys' own palette. */
const TEMPLATES: Record<'item' | 'goal', string[]> = {
  item: [
    '............',
    '.....oo.....',
    '....ohho....',
    '...ohaaho...',
    '..ohaaaaao..',
    '.ohaaaaaaao.',
    '.oaaaaaamao.',
    '..oaaaamao..',
    '...oaamao...',
    '....omao....',
    '.....oo.....',
    '............',
  ],
  goal: [
    '...oooooo...',
    '..ommmmmmo..',
    '.ommddddmmo.',
    '.omddddddmo.',
    '.omddddddmo.',
    '.omddddddmo.',
    '.omdddddamo.',
    '.omddddddmo.',
    '.omddddddmo.',
    '.omddddddmo.',
    '.ommmmmmmmo.',
    'oooooooooooo',
  ],
};

function renderTemplate(rows: string[], t: Theme): Img {
  const out = blank(TILE, TILE);
  const k = Math.floor(TILE / rows.length);
  const off = Math.floor((TILE - k * rows.length) / 2);
  const role: Record<string, RGB> = { o: t.outline, d: t.dark, m: t.mid, l: t.light, a: t.accent, h: t.highlight };
  rows.forEach((row, y) =>
    [...row].forEach((ch, x) => {
      const c = role[ch];
      if (!c) return;
      for (let dy = 0; dy < k; dy++) for (let dx = 0; dx < k; dx++) put(out, off + x * k + dx, off + y * k + dy, c);
    }),
  );
  return out;
}

/** Wall tiles get a chunky brick border so they read as solid. */
function brickify(tile: Img, mortar: RGB): Img {
  for (let y = 0; y < TILE; y++) {
    for (let x = 0; x < TILE; x++) {
      const row = Math.floor(y / 8);
      const bx = (x + (row % 2) * 8) % 16;
      if (y % 8 === 0 || bx === 0) put(tile, x, y, mortar);
    }
  }
  return tile;
}

export function themeFromToys(a: Analysis): Theme {
  const toy = a.creatures.flatMap((c) => creaturePixels(a, c));
  const pal = kmeans(toy.length ? toy : a.background, 6).map(punch);
  const accent = [...pal].sort((x, y) => saturation(y) * luminance(y) - saturation(x) * luminance(x))[0];
  return {
    outline: shade(pal[0], 0.45),
    dark: pal[1],
    mid: pal[3],
    light: pal[4],
    accent,
    highlight: mix(pal[5], [255, 255, 255], 0.4),
    floor: a.background[2] ?? pal[2],
    wall: a.background[0] ?? pal[0],
  };
}

/** heroIndex picks which found creature the player controls; the rest become baddies. */
export function buildSpriteSheet(a: Analysis, heroIndex: number): SpriteSheet {
  const theme = themeFromToys(a);
  const hero = a.creatures[heroIndex] ?? a.creatures[0];
  const enemy = a.creatures.find((c) => c !== hero) ?? hero;
  const bgPal = kmeans(a.background, 5);
  const floorPal = bgPal.map((c) => shade(c, 0.8));
  const wallPal = bgPal.map((c) => shade(c, 0.55));
  return {
    hero: creatureSprite(a, hero),
    enemy: creatureSprite(a, enemy, true),
    item: renderTemplate(TEMPLATES.item, theme),
    goal: renderTemplate(TEMPLATES.goal, theme),
    floor: bandTexture(a, 0.82, 1, floorPal, 1),
    wall: brickify(bandTexture(a, 0.02, 0.3, wallPal, 3), shade(bgPal[0], 0.3)),
  };
}
