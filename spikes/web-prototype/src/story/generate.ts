export type Difficulty = 'easy' | 'normal' | 'hard';

export interface GameForm {
  title: string;
  heroName: string;
  collectible: string; // what the hero gathers, e.g. "star shards"
  villain: string; // what chases the hero, e.g. "shadow cats"
  difficulty: Difficulty;
  story: string; // a few sentences
}

export type Cell = '#' | '.';
export interface Pos { x: number; y: number }

export interface Level {
  name: string;
  intro: string;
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

/** FNV-1a 32-bit over the UTF-8 bytes of a string (spec/level-generator.md). */
export function hash(s: string): number {
  let h = 0x811c9dc5;
  for (const b of new TextEncoder().encode(s)) {
    h ^= b;
    h = Math.imul(h, 0x01000193);
  }
  return h >>> 0;
}

/** The text the seed is hashed from: form fields joined by newlines, in a fixed order. */
export function seedText(f: GameForm): string {
  return [f.title, f.heroName, f.villain, f.collectible, f.difficulty, f.story].join('\n');
}

/** mulberry32: small seeded PRNG so the same story always builds the same game. */
export function rng(seed: number) {
  let a = seed;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function splitSentences(story: string): string[] {
  return story
    .replace(/\s+/g, ' ')
    .split(/(?<=[.!?])\s+/)
    .map((s) => s.trim())
    .filter(Boolean);
}

/** Spread the story's sentences across the levels, keeping the last one for the ending. */
export function chapters(story: string, count: number): { intros: string[]; ending: string } {
  const s = splitSentences(story);
  const ending = s.length > count ? s.pop()! : '';
  const intros: string[] = [];
  for (let i = 0; i < count; i++) {
    const from = Math.floor((i * s.length) / count);
    const to = Math.floor(((i + 1) * s.length) / count);
    intros.push(s.slice(from, to).join(' '));
  }
  return { intros, ending };
}

const SETTINGS: Record<Difficulty, { levels: number; walls: number; enemies: number[]; items: number }> = {
  easy: { levels: 3, walls: 0.14, enemies: [1, 1, 2], items: 3 },
  normal: { levels: 3, walls: 0.18, enemies: [1, 2, 3], items: 4 },
  hard: { levels: 4, walls: 0.22, enemies: [2, 3, 4, 5], items: 5 },
};

function reachable(map: Cell[][], from: Pos): Pos[] {
  const seen = new Set<string>([`${from.x},${from.y}`]);
  const out: Pos[] = [from];
  for (let i = 0; i < out.length; i++) {
    const { x, y } = out[i];
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = x + dx, ny = y + dy;
      const k = `${nx},${ny}`;
      if (map[ny]?.[nx] === '.' && !seen.has(k)) { seen.add(k); out.push({ x: nx, y: ny }); }
    }
  }
  return out;
}

function buildLevel(rand: () => number, wallRate: number, nItems: number, nEnemies: number): Omit<Level, 'name' | 'intro'> {
  for (;;) {
    const map: Cell[][] = Array.from({ length: MAP_H }, (_, y) =>
      Array.from({ length: MAP_W }, (_, x) =>
        x === 0 || y === 0 || x === MAP_W - 1 || y === MAP_H - 1 || rand() < wallRate ? '#' : '.',
      ),
    );
    const start = { x: 1, y: 1 };
    map[1][1] = '.'; map[1][2] = '.'; map[2][1] = '.';
    const open = reachable(map, start);
    if (open.length < (MAP_W * MAP_H) / 2) continue; // too cramped, retry
    // Exit = farthest reachable cell (BFS order), everything else shuffled.
    const exit = open[open.length - 1];
    const pool = open.slice(1, -1).filter((p) => Math.abs(p.x - start.x) + Math.abs(p.y - start.y) > 3);
    for (let i = pool.length - 1; i > 0; i--) {
      const j = Math.floor(rand() * (i + 1));
      [pool[i], pool[j]] = [pool[j], pool[i]];
    }
    // Baddies start well away from the hero so nobody gets caught on the first step.
    const far = (p: Pos) => Math.abs(p.x - start.x) + Math.abs(p.y - start.y) >= 7;
    const enemies = pool.filter(far).slice(0, nEnemies);
    const items = pool.filter((p) => !enemies.includes(p)).slice(0, nItems);
    return { map, start, exit, items, enemies };
  }
}

export function generateGame(form: GameForm): GameSpec {
  const seed = hash(seedText(form));
  const rand = rng(seed);
  const cfg = SETTINGS[form.difficulty];
  const { intros, ending } = chapters(form.story, cfg.levels);
  const levels: Level[] = intros.map((intro, i) => ({
    name: `Chapter ${i + 1}`,
    intro: intro || `${form.heroName} presses on.`,
    ...buildLevel(rand, cfg.walls, cfg.items, cfg.enemies[i] ?? cfg.enemies[cfg.enemies.length - 1]),
  }));
  return {
    form,
    seed,
    levels,
    ending: ending || `${form.heroName} gathered every ${form.collectible} and the ${form.villain} were no more. The end.`,
  };
}
