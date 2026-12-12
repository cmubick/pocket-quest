import { describe, expect, it } from 'vitest';
import { chapters, generateGame, MAP_H, MAP_W, type GameForm, type Level, type Pos } from '../src/story/generate';

const form: GameForm = {
  title: 'Robot Rescue',
  heroName: 'Bolt',
  collectible: 'gears',
  villain: 'chompers',
  difficulty: 'normal',
  story: 'The chompers stole the gears. Bolt must get them back. The caves are dark. Bolt is brave. Everyone cheers at the end!',
};

function reachable(level: Level): Set<string> {
  const seen = new Set([`${level.start.x},${level.start.y}`]);
  const queue: Pos[] = [level.start];
  while (queue.length) {
    const { x, y } = queue.shift()!;
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const k = `${x + dx},${y + dy}`;
      if (level.map[y + dy]?.[x + dx] === '.' && !seen.has(k)) { seen.add(k); queue.push({ x: x + dx, y: y + dy }); }
    }
  }
  return seen;
}

describe('generateGame', () => {
  it('is deterministic for the same story', () => {
    expect(generateGame(form)).toEqual(generateGame(form));
  });

  it('changes when the story changes', () => {
    const other = generateGame({ ...form, story: form.story + ' Then a dragon showed up.' });
    expect(other.seed).not.toBe(generateGame(form).seed);
  });

  it('builds winnable levels for every difficulty', () => {
    for (const difficulty of ['easy', 'normal', 'hard'] as const) {
      const spec = generateGame({ ...form, difficulty });
      for (const level of spec.levels) {
        expect(level.map).toHaveLength(MAP_H);
        expect(level.map[0]).toHaveLength(MAP_W);
        const open = reachable(level);
        expect(open.has(`${level.exit.x},${level.exit.y}`)).toBe(true);
        for (const p of [...level.items, ...level.enemies]) expect(open.has(`${p.x},${p.y}`)).toBe(true);
        const spots = [level.start, level.exit, ...level.items, ...level.enemies].map((p) => `${p.x},${p.y}`);
        expect(new Set(spots).size).toBe(spots.length);
      }
    }
  });
});

describe('chapters', () => {
  it('spreads sentences across levels and keeps the last one as the ending', () => {
    const { intros, ending } = chapters(form.story, 3);
    expect(intros).toHaveLength(3);
    expect(ending).toBe('Everyone cheers at the end!');
    expect(intros.join(' ')).toContain('The chompers stole the gears.');
  });

  it('copes with a one-line story', () => {
    const { intros, ending } = chapters('Bolt goes on an adventure.', 3);
    expect(intros.filter(Boolean)).toHaveLength(1);
    expect(ending).toBe('');
  });
});
