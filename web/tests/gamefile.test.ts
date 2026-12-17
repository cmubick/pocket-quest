import { inflateSync } from 'node:zlib';
import { describe, expect, it } from 'vitest';
import { cleanForm } from '../src/core/form.ts';
import { generateGame } from '../src/core/generator.ts';
import {
  decodeGameFile, encodeGameFile, makeManifest, timestamp, GameFileError, type GameFile,
} from '../src/core/gamefile.ts';
import { encodePNG } from '../src/core/png.ts';
import { crc32, zipRead, zipStore } from '../src/core/zip.ts';
import { sampleArt } from '../src/art/sample-cast.ts';
import { buildGameFile, playableFromFile } from '../src/app/save.ts';

const form = cleanForm({ title: 'Robo Rescue', heroName: 'Bolt', villain: 'chompers', collectible: 'gears', story: 'One. Two. Three. The end!' });

function tiny(n: number) {
  return Uint8Array.from([0x89, 0x50, 0x4e, 0x47, n]);
}

function sampleFile(): GameFile {
  return {
    manifest: makeManifest('ABC', '2026-12-12T19:00:00Z', form, [
      { id: 'p0c0', name: 'Bolt', role: 'hero' },
      { id: 'p1c0', name: 'chompers', role: 'baddie' },
      { id: 'p1c1', name: 'Pip', role: 'friend' },
    ]),
    sprites: { item: tiny(1), goal: tiny(2), floor: tiny(3), wall: tiny(4) },
    castSprites: { p0c0: tiny(5), p1c0: tiny(6), p1c1: tiny(7) },
  };
}

describe('zip', () => {
  it('crc32 matches the standard check value', () => {
    expect(crc32(new TextEncoder().encode('123456789'))).toBe(0xcbf43926);
  });

  it('round-trips stored entries with UTF-8 names', () => {
    const entries: [string, Uint8Array][] = [['a.txt', new TextEncoder().encode('hi')], ['sprites/🦖.png', tiny(9)]];
    const zip = zipStore(entries);
    expect([...zip.subarray(0, 4)]).toStrictEqual([0x50, 0x4b, 0x03, 0x04]);
    expect(zipRead(zip)).toStrictEqual(new Map(entries));
  });
});

describe('.pocketquest', () => {
  it('round-trips the manifest and every sprite', () => {
    const file = sampleFile();
    const back = decodeGameFile(encodeGameFile(file));
    expect(back).toStrictEqual(file);
    expect(back.manifest.seed).toBe(generateGame(form).seed);
  });

  it('writes the manifest the spec describes, with sorted keys', () => {
    const files = zipRead(encodeGameFile(sampleFile()));
    expect([...files.keys()]).toStrictEqual([
      'manifest.json', 'sprites/item.png', 'sprites/goal.png', 'sprites/floor.png', 'sprites/wall.png',
      'sprites/cast/p0c0.png', 'sprites/cast/p1c0.png', 'sprites/cast/p1c1.png',
    ]);
    const json = JSON.parse(new TextDecoder().decode(files.get('manifest.json')));
    expect(Object.keys(json)).toStrictEqual(['cast', 'createdAt', 'form', 'format', 'generator', 'id', 'seed']);
    expect(json.format).toBe(1);
    expect(json.generator).toBe(1);
  });

  it('refuses a newer format and says the app needs updating', () => {
    const file = sampleFile();
    file.manifest.format = 99;
    expect(() => decodeGameFile(encodeGameFile(file))).toThrow(/newer Pocket Quest/);
  });

  it('ignores unknown keys', () => {
    const files = zipRead(encodeGameFile(sampleFile()));
    const json = JSON.parse(new TextDecoder().decode(files.get('manifest.json')));
    json.futureThing = { a: 1 };
    json.form.mood = 'happy';
    files.set('manifest.json', new TextEncoder().encode(JSON.stringify(json)));
    expect(decodeGameFile(zipStore([...files]))).toStrictEqual(sampleFile());
  });

  it('opens early files with no cast, which carry hero.png and enemy.png', () => {
    const file = sampleFile();
    file.manifest = { ...file.manifest, cast: [] };
    const files = zipRead(encodeGameFile({ ...file, castSprites: {}, sprites: { ...file.sprites, hero: tiny(8), enemy: tiny(9) } }));
    const json = JSON.parse(new TextDecoder().decode(files.get('manifest.json')));
    delete json.cast;
    files.set('manifest.json', new TextEncoder().encode(JSON.stringify(json)));
    const back = decodeGameFile(zipStore([...files]));
    expect(back.manifest.cast).toStrictEqual([]);
    expect(back.sprites.hero).toStrictEqual(tiny(8));
  });

  it('refuses files that are not games or miss sprites', () => {
    expect(() => decodeGameFile(new TextEncoder().encode('hello'))).toThrow(GameFileError);
    const files = zipRead(encodeGameFile(sampleFile()));
    files.delete('sprites/wall.png');
    expect(() => decodeGameFile(zipStore([...files]))).toThrow(/wall.png/);
  });

  it('timestamps are UTC with whole seconds', () => {
    expect(timestamp(new Date(Date.UTC(2026, 11, 12, 18, 40, 0, 123)))).toBe('2026-12-12T18:40:00Z');
  });
});

describe('saving the sample game', () => {
  it('writes 64×64 PNGs for the world and the cast, and reads back the same game', () => {
    const data = buildGameFile(form, sampleArt(), 'ID-1', '2026-12-17T00:00:00Z');
    const file = decodeGameFile(data);
    expect(file.manifest.cast.map((c) => [c.role, c.name])).toStrictEqual([
      ['hero', 'Bolt'], ['baddie', 'chompers'], ['friend', 'Sprout'],
    ]);
    for (const png of [...Object.values(file.sprites), ...Object.values(file.castSprites)]) {
      const view = new DataView(png.buffer, png.byteOffset);
      expect(view.getUint32(16)).toBe(64);
      expect(view.getUint32(20)).toBe(64);
    }
    const game = playableFromFile(file);
    expect(game.spec).toStrictEqual(generateGame(form));
    expect(game.friendNames).toStrictEqual(['Sprout']);
  });
});

describe('PNG writer', () => {
  it('stores exactly the pixels it was given', () => {
    const img = sampleArt().hero;
    const png = encodePNG(img);
    expect([...png.subarray(0, 8)]).toStrictEqual([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    // Pull out IDAT, inflate it with Node's zlib, strip the filter bytes and compare.
    let p = 8;
    let idat: Uint8Array = new Uint8Array();
    while (p < png.length) {
      const len = new DataView(png.buffer).getUint32(p);
      const type = new TextDecoder().decode(png.subarray(p + 4, p + 8));
      const body = png.subarray(p + 8, p + 8 + len);
      const crc = new DataView(png.buffer).getUint32(p + 8 + len);
      expect(crc).toBe(crc32(png.subarray(p + 4, p + 8 + len)));
      if (type === 'IDAT') idat = body;
      p += 12 + len;
    }
    const raw = inflateSync(idat);
    const rows: number[] = [];
    for (let y = 0; y < img.height; y++) {
      expect(raw[y * (img.width * 4 + 1)]).toBe(0);
      rows.push(...raw.subarray(y * (img.width * 4 + 1) + 1, (y + 1) * (img.width * 4 + 1)));
    }
    expect(Uint8ClampedArray.from(rows)).toStrictEqual(img.data);
  });
});
