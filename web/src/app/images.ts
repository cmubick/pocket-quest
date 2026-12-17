// Browser-only: turn sprites into things a canvas can draw.
import type { Img } from '../core/png.ts';
import type { Playable } from './save.ts';

export type Sprite = HTMLCanvasElement | ImageBitmap;

export function imgToCanvas(img: Img): HTMLCanvasElement {
  const c = document.createElement('canvas');
  c.width = img.width;
  c.height = img.height;
  c.getContext('2d')!.putImageData(new ImageData(new Uint8ClampedArray(img.data), img.width, img.height), 0, 0);
  return c;
}

function decode(png: Uint8Array): Promise<ImageBitmap> {
  return createImageBitmap(new Blob([png as Uint8Array<ArrayBuffer>], { type: 'image/png' }));
}

export interface Sprites {
  hero: Sprite;
  baddies: Sprite[];
  friends: Sprite[];
  item: Sprite;
  goal: Sprite;
  floor: Sprite;
  wall: Sprite;
}

export async function loadSprites(p: Playable): Promise<Sprites> {
  const [hero, item, goal, floor, wall, baddies, friends] = await Promise.all([
    decode(p.png.hero), decode(p.png.item), decode(p.png.goal), decode(p.png.floor), decode(p.png.wall),
    Promise.all(p.png.baddies.map(decode)), Promise.all(p.png.friends.map(decode)),
  ]);
  return { hero, item, goal, floor, wall, baddies, friends };
}
