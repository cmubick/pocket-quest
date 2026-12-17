// The built-in sample cast, drawn in code, used until characters come from photos.
// Three characters (a robot hero, a toothy monster baddie, a leafy friend) plus the world tiles.
import type { Img } from '../core/png.ts';
import { TILE, blank, ellipse, outline, rect, set, template, triangle, type RGB } from './pixels.ts';

const ORANGE: RGB = [242, 128, 48];
const ORANGE_DARK: RGB = [196, 88, 30];
const STEEL: RGB = [150, 158, 170];
const STEEL_DARK: RGB = [96, 104, 118];
const WHITE: RGB = [250, 250, 245];
const INK: RGB = [36, 34, 48];
const RED: RGB = [226, 60, 52];
const MONSTER: RGB = [118, 128, 140];
const MONSTER_DARK: RGB = [78, 86, 98];
const LEAF: RGB = [86, 176, 84];
const LEAF_DARK: RGB = [52, 124, 58];
const PETAL: RGB = [255, 206, 72];

function robot(): Img {
  const img = blank();
  rect(img, 31, 4, 2, 8, STEEL_DARK); // antenna
  ellipse(img, 32, 5, 3, 3, RED);
  rect(img, 18, 11, 28, 20, ORANGE); // head
  rect(img, 18, 27, 28, 4, ORANGE_DARK);
  rect(img, 22, 15, 20, 10, STEEL); // face plate
  ellipse(img, 27, 20, 3, 3, WHITE);
  ellipse(img, 37, 20, 3, 3, WHITE);
  rect(img, 27, 19, 2, 3, INK);
  rect(img, 37, 19, 2, 3, INK);
  rect(img, 20, 32, 24, 18, STEEL); // body
  rect(img, 25, 36, 14, 8, ORANGE);
  rect(img, 30, 38, 4, 4, RED);
  rect(img, 13, 34, 6, 12, STEEL_DARK); // arms
  rect(img, 45, 34, 6, 12, STEEL_DARK);
  rect(img, 22, 50, 8, 11, ORANGE_DARK); // legs
  rect(img, 34, 50, 8, 11, ORANGE_DARK);
  rect(img, 19, 59, 13, 4, STEEL_DARK);
  rect(img, 32, 59, 13, 4, STEEL_DARK);
  return outline(img);
}

function monster(): Img {
  const img = blank();
  ellipse(img, 32, 34, 24, 22, MONSTER); // body
  ellipse(img, 32, 42, 18, 12, MONSTER_DARK);
  ellipse(img, 22, 22, 7, 7, WHITE); // eyes
  ellipse(img, 42, 22, 7, 7, WHITE);
  ellipse(img, 23, 23, 3, 3, INK);
  ellipse(img, 43, 23, 3, 3, INK);
  rect(img, 15, 35, 34, 10, INK); // mouth
  for (let i = 0; i < 6; i++) {
    triangle(img, 15 + i * 5.7, 35, 20.7 + i * 5.7, 35, 17.8 + i * 5.7, 40, WHITE);
    triangle(img, 18 + i * 5.2, 45, 23 + i * 5.2, 45, 20.5 + i * 5.2, 41, WHITE);
  }
  triangle(img, 12, 16, 18, 6, 22, 15, MONSTER_DARK); // horns
  triangle(img, 42, 15, 46, 6, 52, 16, MONSTER_DARK);
  rect(img, 18, 54, 9, 9, MONSTER_DARK); // feet
  rect(img, 37, 54, 9, 9, MONSTER_DARK);
  return outline(img);
}

function sprout(): Img {
  const img = blank();
  triangle(img, 32, 4, 18, 18, 32, 20, LEAF_DARK); // leaves
  triangle(img, 32, 4, 46, 18, 32, 20, LEAF);
  ellipse(img, 32, 40, 18, 20, LEAF); // body
  ellipse(img, 32, 46, 12, 12, PETAL);
  ellipse(img, 26, 34, 4, 4, WHITE);
  ellipse(img, 38, 34, 4, 4, WHITE);
  rect(img, 26, 33, 2, 3, INK);
  rect(img, 38, 33, 2, 3, INK);
  rect(img, 29, 42, 6, 2, INK); // smile
  set(img, 28, 41, INK);
  set(img, 35, 41, INK);
  rect(img, 22, 58, 7, 5, LEAF_DARK);
  rect(img, 35, 58, 7, 5, LEAF_DARK);
  return outline(img);
}

function floor(): Img {
  const img = blank();
  const planks: RGB[] = [[182, 140, 98], [170, 128, 88], [190, 148, 104], [176, 134, 92]];
  for (let y = 0; y < TILE; y++) {
    const band = Math.floor(y / 16);
    for (let x = 0; x < TILE; x++) {
      const base = planks[band];
      const grain = ((x * 7 + y * 3 + band * 11) % 23) < 2 ? -18 : 0;
      const seam = y % 16 === 15 || (x === (band % 2 ? 20 : 44) && true) ? -40 : 0;
      set(img, x, y, [base[0] + grain + seam, base[1] + grain + seam, base[2] + grain + seam]);
    }
  }
  return img;
}

function wall(): Img {
  const img = blank();
  for (let y = 0; y < TILE; y++) {
    for (let x = 0; x < TILE; x++) {
      const row = Math.floor(y / 16);
      const mortar = y % 16 === 0 || (x + (row % 2) * 16) % 32 === 0;
      const speck = ((x * 13 + y * 29) % 17) < 2 ? -10 : 0;
      set(img, x, y, mortar ? [58, 52, 62] : [104 + speck, 96 + speck, 112 + speck]);
    }
  }
  return img;
}

const STAR = [
  '.....YY.....',
  '.....YY.....',
  '....YWYY....',
  '....YYYY....',
  'YYYYYWYYYYYY',
  '.YYYYYYYYYY.',
  '..YYYYYYYO..',
  '...YYYYYO...',
  '..YYYOOYYY..',
  '..YYO..OYY..',
  '.YYO....OYY.',
  '.OO......OO.',
] as const;

const DOOR = [
  '...OOOOOO...',
  '..OGGGGGGO..',
  '.OGGGGGGGGO.',
  '.OGGGGGGGGO.',
  '.OGGGGGGGGO.',
  '.OGGGGGGGGO.',
  '.OGGGGGGRGO.',
  '.OGGGGGGRGO.',
  '.OGGGGGGGGO.',
  '.OGGGGGGGGO.',
  '.OGGGGGGGGO.',
  'OOOOOOOOOOOO',
] as const;

export interface SampleCastMember {
  id: string;
  role: 'hero' | 'baddie' | 'friend';
  /** Fixed name for characters the form doesn't name. */
  name?: string;
  sprite: Img;
}

export interface Art {
  hero: Img;
  /** As drawn (facing right). The game draws them mirrored, facing the hero. Enemies take turns using them. */
  baddies: Img[];
  friends: { name: string; sprite: Img }[];
  item: Img;
  goal: Img;
  floor: Img;
  wall: Img;
}

export function sampleCast(): SampleCastMember[] {
  return [
    { id: 'sample-robot', role: 'hero', sprite: robot() },
    { id: 'sample-monster', role: 'baddie', sprite: monster() },
    { id: 'sample-sprout', role: 'friend', name: 'Sprout', sprite: sprout() },
  ];
}

export function sampleWorld(): Pick<Art, 'item' | 'goal' | 'floor' | 'wall'> {
  return {
    item: outline(template(STAR, { Y: PETAL, W: WHITE, O: ORANGE })),
    goal: outline(template(DOOR, { O: STEEL_DARK, G: LEAF_DARK, R: ORANGE })),
    floor: floor(),
    wall: wall(),
  };
}

export function sampleArt(): Art {
  const cast = sampleCast();
  return {
    hero: cast.find((c) => c.role === 'hero')!.sprite,
    baddies: cast.filter((c) => c.role === 'baddie').map((c) => c.sprite),
    friends: cast.filter((c) => c.role === 'friend').map((c) => ({ name: c.name ?? 'Friend', sprite: c.sprite })),
    ...sampleWorld(),
  };
}
