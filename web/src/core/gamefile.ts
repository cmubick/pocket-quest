// The `.pocketquest` game file, per spec/game-format.md: a stored zip with manifest.json and sprite PNGs.
// Sprites travel as PNG bytes; encoding and decoding pixels is the caller's job.
import { DIFFICULTIES, GENERATOR_VERSION, seedOf, type GameForm } from './generator.ts';
import { zipRead, zipStore } from './zip.ts';

export const FORMAT_VERSION = 1;

export type Role = 'hero' | 'baddie' | 'friend';
export interface CastMember {
  id: string;
  name: string;
  role: Role;
}

export interface Manifest {
  format: number;
  id: string;
  createdAt: string;
  form: GameForm;
  seed: number;
  generator: number;
  /** Empty in early files, which carry sprites/hero.png and sprites/enemy.png instead. */
  cast: CastMember[];
}

export const WORLD_SPRITES = ['item', 'goal', 'floor', 'wall'] as const;
export const LEGACY_SPRITES = ['hero', 'enemy'] as const;
export type SpriteName = (typeof WORLD_SPRITES)[number] | (typeof LEGACY_SPRITES)[number];

export interface GameFile {
  manifest: Manifest;
  /** PNG bytes per world sprite (and, in early files, hero and enemy). */
  sprites: Partial<Record<SpriteName, Uint8Array>>;
  /** PNG bytes per cast member id. */
  castSprites: Record<string, Uint8Array>;
}

export type ReadErrorKind = 'notAZip' | 'missing' | 'newerFormat' | 'newerGenerator' | 'badManifest';
export class GameFileError extends Error {
  readonly kind: ReadErrorKind;
  constructor(kind: ReadErrorKind, message: string) {
    super(message);
    this.kind = kind;
  }
}

/** `2026-12-12T18:40:00Z`: UTC, whole seconds. */
export function timestamp(d: Date): string {
  return d.toISOString().replace(/\.\d{3}Z$/, 'Z');
}

export function makeManifest(id: string, createdAt: string, form: GameForm, cast: CastMember[]): Manifest {
  return { format: FORMAT_VERSION, id, createdAt, form, seed: seedOf(form), generator: GENERATOR_VERSION, cast };
}

/** Pretty JSON with sorted keys, like the iOS writer, so files from both apps look alike. */
function sortedJSON(value: unknown): string {
  const sort = (v: unknown): unknown =>
    Array.isArray(v)
      ? v.map(sort)
      : v && typeof v === 'object'
        ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, sort((v as Record<string, unknown>)[k])]))
        : v;
  return JSON.stringify(sort(value), null, 2);
}

export function encodeGameFile(file: GameFile): Uint8Array {
  const entries: [string, Uint8Array][] = [['manifest.json', new TextEncoder().encode(sortedJSON(file.manifest))]];
  for (const name of [...WORLD_SPRITES, ...LEGACY_SPRITES]) {
    const png = file.sprites[name];
    if (png) entries.push([`sprites/${name}.png`, png]);
  }
  for (const m of file.manifest.cast) {
    const png = file.castSprites[m.id];
    if (png) entries.push([`sprites/cast/${m.id}.png`, png]);
  }
  return zipStore(entries);
}

const isString = (v: unknown): v is string => typeof v === 'string';

function parseManifest(raw: Record<string, unknown>): Manifest {
  const form = raw.form as Record<string, unknown> | undefined;
  const ok =
    typeof raw.format === 'number' && isString(raw.id) && isString(raw.createdAt) && typeof raw.seed === 'number' &&
    typeof raw.generator === 'number' && form && isString(form.title) && isString(form.heroName) &&
    isString(form.villain) && isString(form.collectible) && isString(form.story) &&
    DIFFICULTIES.includes(form.difficulty as never);
  if (!ok) throw new GameFileError('badManifest', 'manifest.json is missing fields');
  const cast = Array.isArray(raw.cast) ? raw.cast : [];
  // Unknown keys are dropped here, so later versions can add fields.
  return {
    format: raw.format as number,
    id: raw.id as string,
    createdAt: raw.createdAt as string,
    form: {
      title: form.title as string,
      heroName: form.heroName as string,
      villain: form.villain as string,
      collectible: form.collectible as string,
      difficulty: form.difficulty as GameForm['difficulty'],
      story: form.story as string,
    },
    seed: raw.seed as number,
    generator: raw.generator as number,
    cast: cast.map((c: Record<string, unknown>) => {
      if (!isString(c?.id) || !isString(c.name) || !['hero', 'baddie', 'friend'].includes(c.role as string))
        throw new GameFileError('badManifest', 'manifest.json has a bad cast entry');
      return { id: c.id, name: c.name, role: c.role as Role };
    }),
  };
}

export function decodeGameFile(data: Uint8Array): GameFile {
  let files: Map<string, Uint8Array>;
  try {
    files = zipRead(data);
  } catch {
    throw new GameFileError('notAZip', 'This is not a Pocket Quest game file.');
  }
  const m = files.get('manifest.json');
  if (!m) throw new GameFileError('missing', 'manifest.json is missing');
  let raw: Record<string, unknown>;
  try {
    raw = JSON.parse(new TextDecoder().decode(m));
  } catch {
    throw new GameFileError('badManifest', 'manifest.json is not JSON');
  }
  // Check the version first, so a newer file gets a clear message.
  if (typeof raw.format === 'number' && raw.format > FORMAT_VERSION)
    throw new GameFileError('newerFormat', 'This game was made with a newer Pocket Quest. Update the app to open it.');
  const manifest = parseManifest(raw);
  if (manifest.generator > GENERATOR_VERSION)
    throw new GameFileError('newerGenerator', 'This game was made with a newer Pocket Quest. Update the app to open it.');

  const sprites: GameFile['sprites'] = {};
  for (const name of [...WORLD_SPRITES, ...LEGACY_SPRITES]) {
    const png = files.get(`sprites/${name}.png`);
    if (png) sprites[name] = png;
  }
  for (const name of WORLD_SPRITES) if (!sprites[name]) throw new GameFileError('missing', `sprites/${name}.png is missing`);
  const castSprites: Record<string, Uint8Array> = {};
  for (const c of manifest.cast) {
    const png = files.get(`sprites/cast/${c.id}.png`);
    if (!png) throw new GameFileError('missing', `sprites/cast/${c.id}.png is missing`);
    castSprites[c.id] = png;
  }
  if (manifest.cast.length === 0 && (!sprites.hero || !sprites.enemy))
    throw new GameFileError('missing', 'sprites/hero.png is missing');
  return { manifest, sprites, castSprites };
}
