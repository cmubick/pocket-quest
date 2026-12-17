// Turning the game on screen into a `.pocketquest` file and back. Pure, so it is tested in Node;
// the page only adds the download and the file picker.
import type { Art } from '../art/sample-cast.ts';
import { generateGame, type GameForm, type GameSpec } from '../core/generator.ts';
import { decodeGameFile, encodeGameFile, makeManifest, type CastMember, type GameFile } from '../core/gamefile.ts';
import { encodePNG } from '../core/png.ts';

/** A game ready to play: levels rebuilt from the form, sprites as PNG bytes (the page decodes them). */
export interface Playable {
  spec: GameSpec;
  friendNames: string[];
  png: {
    hero: Uint8Array;
    /** Drawn mirrored. With no baddies, the hero's mirror image plays the baddie. */
    baddies: Uint8Array[];
    friends: Uint8Array[];
    item: Uint8Array;
    goal: Uint8Array;
    floor: Uint8Array;
    wall: Uint8Array;
  };
}

/** The sample cast saved as a game. Names come from the form: the hero is `heroName`, the baddie is `villain`. */
export function buildGameFile(form: GameForm, art: Art, id: string, createdAt: string): Uint8Array {
  const cast: CastMember[] = [
    { id: 'hero', name: form.heroName, role: 'hero' },
    ...art.baddies.map((_, i): CastMember => ({ id: `baddie${i}`, name: form.villain, role: 'baddie' })),
    ...art.friends.map((f, i): CastMember => ({ id: `friend${i}`, name: f.name, role: 'friend' })),
  ];
  const castSprites: Record<string, Uint8Array> = { hero: encodePNG(art.hero) };
  art.baddies.forEach((b, i) => (castSprites[`baddie${i}`] = encodePNG(b)));
  art.friends.forEach((f, i) => (castSprites[`friend${i}`] = encodePNG(f.sprite)));
  const file: GameFile = {
    manifest: makeManifest(id, createdAt, form, cast),
    sprites: { item: encodePNG(art.item), goal: encodePNG(art.goal), floor: encodePNG(art.floor), wall: encodePNG(art.wall) },
    castSprites,
  };
  return encodeGameFile(file);
}

export function playableFromFile(file: GameFile): Playable {
  const { manifest: m, sprites: s, castSprites } = file;
  const spec = generateGame(m.form);
  const world = { item: s.item!, goal: s.goal!, floor: s.floor!, wall: s.wall! };
  const hero = m.cast.find((c) => c.role === 'hero');
  if (!hero) {
    // Files from before casts: one hero and one baddie sprite.
    return { spec, friendNames: [], png: { hero: s.hero!, baddies: [s.enemy!], friends: [], ...world } };
  }
  const baddies = m.cast.filter((c) => c.role === 'baddie').map((c) => castSprites[c.id]);
  const friends = m.cast.filter((c) => c.role === 'friend');
  return {
    spec,
    friendNames: friends.map((f) => f.name.trim() || 'Friend'),
    png: {
      hero: castSprites[hero.id],
      baddies: baddies.length ? baddies : [castSprites[hero.id]],
      friends: friends.map((f) => castSprites[f.id]),
      ...world,
    },
  };
}

export function openGameFile(data: Uint8Array): Playable {
  return playableFromFile(decodeGameFile(data));
}
