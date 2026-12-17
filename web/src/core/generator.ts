// The level generator, per spec/level-generator.md. Same form in, same game out, on every platform.
import { fnv1a32, Mulberry32 } from './random.ts';

export type Difficulty = 'easy' | 'normal' | 'hard';
export const DIFFICULTIES: readonly Difficulty[] = ['easy', 'normal', 'hard'];

/** What the kid fills in (§1). The app trims and fills defaults before generating. */
export interface GameForm {
  title: string;
  heroName: string;
  /** What the baddies are called, plural ("chompers"). */
  villain: string;
  /** What the hero collects, plural ("gears"). */
  collectible: string;
  difficulty: Difficulty;
  story: string;
}

export interface Pos {
  x: number;
  y: number;
}

export type Cell = '#' | '.';

export interface Level {
  name: string;
  intro: string;
  /** map[y][x] */
  map: Cell[][];
  start: Pos;
  exit: Pos;
  items: Pos[];
  enemies: Pos[];
}

export interface GameSpec {
  form: GameForm;
  seed: number;
  levels: Level[];
  ending: string;
}

export const MAP_W = 16;
export const MAP_H = 12;
/** The level generator version written to `.pocketquest` files. */
export const GENERATOR_VERSION = 1;

interface Settings {
  levels: number;
  wallChance: number;
  items: number;
  enemies: number[];
}

/** §5 */
export const SETTINGS: Record<Difficulty, Settings> = {
  easy: { levels: 3, wallChance: 0.14, items: 3, enemies: [1, 1, 2] },
  normal: { levels: 3, wallChance: 0.18, items: 4, enemies: [1, 2, 3] },
  hard: { levels: 4, wallChance: 0.22, items: 5, enemies: [2, 3, 4, 5] },
};

/** §2 */
export function seedText(f: GameForm): string {
  return [f.title, f.heroName, f.villain, f.collectible, f.difficulty, f.story].join('\n');
}

export function seedOf(f: GameForm): number {
  return fnv1a32(seedText(f));
}

/** §4 steps 1–2. */
export function splitSentences(story: string): string[] {
  return story
    .replace(/\s+/g, ' ')
    .split(/(?<=[.!?])\s+/)
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
}

/** §4 steps 3–4: one intro per level, plus the ending ('' when there was no spare sentence). */
export function chapters(story: string, count: number): { intros: string[]; ending: string } {
  const s = splitSentences(story);
  const ending = s.length > count ? s.pop()! : '';
  const intros: string[] = [];
  for (let i = 0; i < count; i++) {
    intros.push(s.slice(Math.floor((i * s.length) / count), Math.floor(((i + 1) * s.length) / count)).join(' '));
  }
  return { intros, ending };
}

export function distance(a: Pos, b: Pos): number {
  return Math.abs(a.x - b.x) + Math.abs(a.y - b.y);
}

export function samePos(a: Pos, b: Pos): boolean {
  return a.x === b.x && a.y === b.y;
}

export function isOpen(map: Cell[][], p: Pos): boolean {
  return map[p.y]?.[p.x] === '.';
}

/** §6 step 3: breadth-first flood fill, neighbours right, left, down, up. Start first. */
export function reachable(map: Cell[][], start: Pos): Pos[] {
  const seen = new Set<number>([start.y * MAP_W + start.x]);
  const out: Pos[] = [start];
  for (let i = 0; i < out.length; i++) {
    const { x, y } = out[i];
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const n = { x: x + dx, y: y + dy };
      const k = n.y * MAP_W + n.x;
      if (isOpen(map, n) && !seen.has(k)) {
        seen.add(k);
        out.push(n);
      }
    }
  }
  return out;
}

/** §6 step 7: Fisher–Yates from the back. */
function shuffle<T>(list: T[], rng: Mulberry32): void {
  for (let i = list.length - 1; i > 0; i--) {
    const j = rng.nextInt(i + 1);
    [list[i], list[j]] = [list[j], list[i]];
  }
}

/** §6: one level from the shared stream. */
function buildLevel(rng: Mulberry32, s: Settings, nEnemies: number): Omit<Level, 'name' | 'intro'> {
  const start: Pos = { x: 1, y: 1 };
  for (;;) {
    const map: Cell[][] = [];
    for (let y = 0; y < MAP_H; y++) {
      const row: Cell[] = [];
      for (let x = 0; x < MAP_W; x++) {
        const border = x === 0 || y === 0 || x === MAP_W - 1 || y === MAP_H - 1;
        row.push(border || rng.next() < s.wallChance ? '#' : '.');
      }
      map.push(row);
    }
    map[1][1] = '.';
    map[1][2] = '.';
    map[2][1] = '.';
    const open = reachable(map, start);
    if (open.length < (MAP_W * MAP_H) / 2) continue;
    const exit = open[open.length - 1];
    const pool = open.slice(1, -1).filter((p) => distance(p, start) > 3);
    shuffle(pool, rng);
    const enemies = pool.filter((p) => distance(p, start) >= 7).slice(0, nEnemies);
    const items = pool.filter((p) => !enemies.includes(p)).slice(0, s.items);
    return { map, start, exit, items, enemies };
  }
}

/** Build the whole game from the form (§2–6). */
export function generateGame(form: GameForm): GameSpec {
  const seed = seedOf(form);
  const rng = new Mulberry32(seed);
  const s = SETTINGS[form.difficulty];
  const { intros, ending } = chapters(form.story, s.levels);
  const levels = intros.map((intro, i): Level => ({
    name: `Chapter ${i + 1}`,
    intro: intro || `${form.heroName} presses on.`,
    ...buildLevel(rng, s, s.enemies[i] ?? s.enemies[s.enemies.length - 1]),
  }));
  return {
    form,
    seed,
    levels,
    ending: ending || `${form.heroName} gathered every ${form.collectible} and the ${form.villain} were no more. The end.`,
  };
}

/** Up to this many friends stand in one level (§7). */
export const FRIENDS_PER_LEVEL = 3;

/**
 * §7: where friends stand in each level, from their own stream so friends never change walls, items or baddies.
 * `friends` is how many friends are in the cast; each level gets `min(friends, 3)` cells.
 */
export function placeFriends(spec: GameSpec, friends: number): Pos[][] {
  const f = Math.min(friends, FRIENDS_PER_LEVEL);
  if (f <= 0) return spec.levels.map(() => []);
  const rng = new Mulberry32((spec.seed ^ 0xf12ed5) >>> 0);
  return spec.levels.map((level) => {
    const taken = [level.exit, ...level.items, ...level.enemies];
    const pool = reachable(level.map, level.start).filter(
      (p) => !taken.some((t) => samePos(t, p)) && distance(p, level.start) > 2,
    );
    shuffle(pool, rng);
    return pool.slice(0, f);
  });
}

/** §7: slot `slot` of level `level` is this friend number, in cast order. */
export function friendIndex(level: number, slot: number, friends: number): number {
  return (level * FRIENDS_PER_LEVEL + slot) % friends;
}
