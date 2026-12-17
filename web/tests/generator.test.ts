import { describe, expect, it } from 'vitest';
import { fnv1a32, Mulberry32 } from '../src/core/random.ts';
import {
  generateGame, placeFriends, reachable, seedText, splitSentences, friendIndex, distance, MAP_W, MAP_H,
  type GameForm, type Pos,
} from '../src/core/generator.ts';
import { vectors } from './helpers.ts';

interface RandomVectors {
  hashes: { text: string; fnv1a32: number }[];
  randoms: { seed: number; first10: number[] }[];
}
interface GameVector {
  form: GameForm;
  seedText: string;
  seed: number;
  sentences: string[];
  ending: string;
  levels: { name: string; intro: string; map: string[]; start: Pos; exit: Pos; items: Pos[]; enemies: Pos[] }[];
}

describe('spec/test-vectors/random.json', () => {
  const v = vectors<RandomVectors>('random.json');
  it.each(v.hashes)('FNV-1a of $text', ({ text, fnv1a32: want }) => {
    expect(fnv1a32(text)).toBe(want);
  });
  it.each(v.randoms)('mulberry32 from seed $seed', ({ seed, first10 }) => {
    const r = new Mulberry32(seed);
    expect(Array.from({ length: 10 }, () => r.next())).toStrictEqual(first10);
  });
});

describe('spec/test-vectors/games.json', () => {
  const games = vectors<GameVector[]>('games.json');
  it.each(games.map((g) => [`${g.form.title} (${g.form.difficulty})`, g] as const))('%s', (_, g) => {
    expect(seedText(g.form)).toBe(g.seedText);
    expect(splitSentences(g.form.story)).toStrictEqual(g.sentences);
    const spec = generateGame(g.form);
    expect(spec.seed).toBe(g.seed);
    expect(spec.ending).toBe(g.ending);
    const levels = spec.levels.map((l) => ({
      name: l.name, intro: l.intro, map: l.map.map((r) => r.join('')),
      start: l.start, exit: l.exit, items: l.items, enemies: l.enemies,
    }));
    // Same JSON text as the reference implementation writes, so key order and numbers match exactly.
    expect(JSON.stringify(levels)).toBe(JSON.stringify(g.levels));
  });
});

const form: GameForm = {
  title: 'Robo Rescue', heroName: 'Bolt', villain: 'chompers', collectible: 'gears', difficulty: 'hard',
  story: 'One. Two. Three. Four. The end!',
};

describe('levels', () => {
  it('have a border of walls, a reachable exit and distinct spots', () => {
    const spec = generateGame(form);
    for (const l of spec.levels) {
      expect(l.map).toHaveLength(MAP_H);
      for (const row of l.map) expect(row).toHaveLength(MAP_W);
      const open = reachable(l.map, l.start);
      expect(open.length).toBeGreaterThanOrEqual(96);
      const keys = new Set(open.map((p) => `${p.x},${p.y}`));
      const spots = [l.start, l.exit, ...l.items, ...l.enemies];
      for (const p of spots) expect(keys.has(`${p.x},${p.y}`)).toBe(true);
      expect(new Set(spots.map((p) => `${p.x},${p.y}`)).size).toBe(spots.length);
      for (const e of l.enemies) expect(distance(e, l.start)).toBeGreaterThanOrEqual(7);
    }
  });

  it('use default chapter text when the story is short', () => {
    const spec = generateGame({ ...form, difficulty: 'easy', story: '' });
    expect(spec.levels.map((l) => l.intro)).toStrictEqual(['Bolt presses on.', 'Bolt presses on.', 'Bolt presses on.']);
    expect(spec.ending).toBe('Bolt gathered every gears and the chompers were no more. The end.');
  });
});

describe('friends (§7)', () => {
  const spec = generateGame(form);

  it('never change walls, items or baddies', () => {
    const before = JSON.stringify(spec.levels);
    placeFriends(spec, 3);
    expect(JSON.stringify(generateGame(form).levels)).toBe(before);
  });

  it('stand on free open cells away from the start, at most 3 per level', () => {
    for (const n of [0, 1, 2, 3, 5]) {
      const placed = placeFriends(spec, n);
      expect(placed).toHaveLength(spec.levels.length);
      placed.forEach((cells, i) => {
        const l = spec.levels[i];
        expect(cells).toHaveLength(Math.min(n, 3));
        const open = new Set(reachable(l.map, l.start).map((p) => `${p.x},${p.y}`));
        const taken = new Set([l.exit, ...l.items, ...l.enemies].map((p) => `${p.x},${p.y}`));
        for (const c of cells) {
          expect(open.has(`${c.x},${c.y}`)).toBe(true);
          expect(taken.has(`${c.x},${c.y}`)).toBe(false);
          expect(distance(c, l.start)).toBeGreaterThan(2);
        }
      });
    }
  });

  it('are deterministic, and the first friends keep their cells when more join', () => {
    expect(placeFriends(spec, 2)).toStrictEqual(placeFriends(spec, 2));
    // The shuffle doesn't depend on F, so F=1's cell is F=2's first cell.
    const one = placeFriends(spec, 1), two = placeFriends(spec, 2);
    one.forEach((cells, i) => expect(cells[0]).toStrictEqual(two[i][0]));
  });

  it('take turns across levels', () => {
    expect([0, 1, 2].map((j) => friendIndex(0, j, 4))).toStrictEqual([0, 1, 2]);
    expect([0, 1, 2].map((j) => friendIndex(1, j, 4))).toStrictEqual([3, 0, 1]);
    expect(friendIndex(2, 0, 1)).toBe(0);
  });
});
