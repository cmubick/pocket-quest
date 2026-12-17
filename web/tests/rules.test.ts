import { describe, expect, it } from 'vitest';
import { generateGame, samePos, type GameForm, type GameSpec } from '../src/core/generator.ts';
import { Mulberry32 } from '../src/core/random.ts';
import {
  GameSession, HOLD_DELAY_MS, SAFE_MS, STARTING_HEARTS, WALK_STEP_MS, friendLine, type GameEvent,
} from '../src/core/rules.ts';
import { path } from './helpers.ts';

const form: GameForm = {
  title: 'Robo Rescue', heroName: 'Bolt', villain: 'chompers', collectible: 'gears', difficulty: 'easy',
  story: 'One. Two. Three. The end!',
};

/** A session with no baddies, so walking tests aren't disturbed. */
function calm(spec: GameSpec = generateGame(form)): GameSession {
  return new GameSession({ ...spec, levels: spec.levels.map((l) => ({ ...l, enemies: [] })) }, 0);
}

function play(s: GameSession) {
  expect(s.phase).toBe('intro');
  s.continue();
  expect(s.phase).toBe('playing');
}

/** Collect every item then walk to the exit, stepping directly. Returns all events. */
function clearLevel(s: GameSession): GameEvent[] {
  const events: GameEvent[] = [];
  while (s.items.length) {
    for (const d of path(s.level, s.hero, s.items[0])!) events.push(...s.step(d));
  }
  for (const d of path(s.level, s.hero, s.level.exit)!) events.push(...s.step(d));
  return events;
}

describe('moving', () => {
  it('walls block and nothing moves before the story card is closed', () => {
    const s = calm();
    expect(s.step('right')).toStrictEqual([]);
    play(s);
    expect(s.step('up')).toStrictEqual([{ type: 'blocked' }]);
    expect(s.step('left')).toStrictEqual([{ type: 'blocked' }]);
    expect(s.hero).toStrictEqual({ x: 1, y: 1 });
    expect(s.step('right')).toStrictEqual([{ type: 'moved' }]);
    expect(s.hero).toStrictEqual({ x: 2, y: 1 });
  });

  it('holding a direction steps at once, again after 250 ms, then every 140 ms', () => {
    // A level with a long open corridor along y = 1.
    const spec = generateGame(form);
    const level = spec.levels[0];
    const map = level.map.map((row, y) => row.map((c, x) => (y === 1 && x > 0 && x < 15 ? '.' : c)));
    const s = calm({ ...spec, levels: [{ ...level, map, items: [], exit: { x: 14, y: 10 } }] });
    play(s);
    s.hold('right');
    expect(s.hero.x).toBe(2);
    s.tick(HOLD_DELAY_MS - 1);
    expect(s.hero.x).toBe(2);
    s.tick(1);
    expect(s.hero.x).toBe(3);
    s.tick(WALK_STEP_MS * 3);
    expect(s.hero.x).toBe(6);
    s.hold(null);
    s.tick(1000);
    expect(s.hero.x).toBe(6);
    // Turning steps the new way at once.
    s.hold('right');
    s.hold('left');
    expect(s.hero.x).toBe(6);
  });
});

describe('items and the exit', () => {
  it('the exit stays shut until every item is collected, then finishes the level', () => {
    const s = calm();
    play(s);
    const l = s.level;
    for (const d of path(l, s.hero, l.exit, l.items)!) s.step(d);
    expect(samePos(s.hero, l.exit)).toBe(true);
    expect(s.phase).toBe('playing');
    const events = clearLevel(s);
    expect(events.filter((e) => e.type === 'collected')).toHaveLength(l.items.length);
    expect(events).toContainEqual({ type: 'exitOpened' });
    expect(events.at(-1)).toStrictEqual({ type: 'levelComplete' });
    expect(s.phase).toBe('levelDone');
  });

  it('plays through every level to the end, keeping hearts', () => {
    const s = calm();
    for (let i = 0; i < s.spec.levels.length; i++) {
      expect(s.levelIndex).toBe(i);
      play(s);
      const last = clearLevel(s).at(-1);
      if (i < s.spec.levels.length - 1) {
        expect(last).toStrictEqual({ type: 'levelComplete' });
        s.continue();
      } else {
        expect(last).toStrictEqual({ type: 'gameComplete' });
        expect(s.phase).toBe('won');
      }
    }
    expect(s.hearts).toBe(STARTING_HEARTS);
  });
});

describe('baddies', () => {
  it('step on their own clock, stay on open cells and are deterministic', () => {
    const a = new GameSession(generateGame(form));
    const b = new GameSession(generateGame(form));
    play(a);
    play(b);
    const start = a.enemies.map((e) => ({ ...e }));
    a.tick(649);
    b.tick(649);
    expect(a.enemies).toStrictEqual(start);
    for (let i = 0; i < 300; i++) {
      a.tick(650);
      b.tick(325);
      b.tick(325);
      expect(a.enemies).toStrictEqual(b.enemies);
      for (const e of a.enemies) expect(a.level.map[e.y][e.x]).toBe('.');
      if (a.phase !== 'playing') break;
    }
  });

  it('follow the spec rule: random open direction, then half the time the closest one', () => {
    const s = new GameSession(generateGame(form));
    play(s);
    // Re-run the rule by hand with the same stream and compare.
    const rng = new Mulberry32((s.spec.seed ^ 0x5eed) >>> 0);
    const order = [[1, 0], [-1, 0], [0, 1], [0, -1]];
    for (let step = 0; step < 50; step++) {
      const want = s.enemies.map((e) => {
        const open = order.filter(([dx, dy]) => s.level.map[e.y + dy]?.[e.x + dx] === '.');
        if (!open.length) return e;
        let d = open[rng.nextInt(open.length)];
        if (rng.next() < 0.5) {
          const dist = (o: number[]) => Math.abs(e.x + o[0] - s.hero.x) + Math.abs(e.y + o[1] - s.hero.y);
          d = open.reduce((best, o) => (dist(o) < dist(best) ? o : best));
        }
        return { x: e.x + d[0], y: e.y + d[1] };
      });
      s.moveBaddies();
      expect(s.enemies).toStrictEqual(want);
    }
  });

  it('a catch costs a heart, sends the hero home and gives 1.5 s of safety; no hearts is game over', () => {
    const s = new GameSession(generateGame(form));
    play(s);
    expect(s.safeMs).toBe(SAFE_MS);
    const events: GameEvent[] = [];
    // Park a baddie on the hero by hand: safe for the first 1.5 s, caught after.
    const sitOnHero = () => { s.enemies[0] = { ...s.hero }; };
    s.step('right');
    sitOnHero();
    events.push(...s.tick(SAFE_MS - 10));
    expect(events).toStrictEqual([]);
    sitOnHero();
    events.push(...s.tick(10));
    expect(events).toStrictEqual([{ type: 'hurt', heartsLeft: 2 }]);
    expect(s.hero).toStrictEqual(s.level.start);
    expect(s.safeMs).toBe(SAFE_MS);
    for (const left of [1, 0]) {
      s.enemies[0] = { ...s.level.enemies[0] }; // far away: it can't reach the hero during the safe time
      expect(s.tick(SAFE_MS)).toStrictEqual([]);
      sitOnHero();
      const e = s.tick(1);
      expect(e).toStrictEqual([left ? { type: 'hurt', heartsLeft: left } : { type: 'gameOver' }]);
    }
    expect(s.phase).toBe('gameOver');
    expect(s.tick(10_000)).toStrictEqual([]);
    // Try again: the same level, 3 hearts, its story card first.
    const level = s.levelIndex;
    s.continue();
    expect(s.phase).toBe('intro');
    expect(s.levelIndex).toBe(level);
    expect(s.hearts).toBe(STARTING_HEARTS);
    expect(s.enemies).toStrictEqual(s.level.enemies);
  });

  it('standing still, the hero is caught three times and the game ends', () => {
    const s = new GameSession(generateGame(form));
    play(s);
    let hurt = 0;
    for (let t = 0; t < 600_000 && s.phase === 'playing'; t += 50) {
      for (const e of s.tick(50)) if (e.type === 'hurt' || e.type === 'gameOver') hurt++;
    }
    expect(s.phase).toBe('gameOver');
    expect(hurt).toBe(STARTING_HEARTS);
  });
});

describe('friends', () => {
  it('stand still, block no one, and speak when the hero steps on them', () => {
    const spec = generateGame(form);
    const s = new GameSession({ ...spec, levels: spec.levels.map((l) => ({ ...l, enemies: [] })) }, 2);
    play(s);
    expect(s.friends).toHaveLength(2);
    const target = s.friends[1];
    const events = path(s.level, s.hero, target)!.flatMap((d) => s.step(d));
    expect(events).toContainEqual({ type: 'metFriend', slot: 1, friend: 1 });
    expect(samePos(s.hero, target)).toBe(true);
  });

  it('give hints in the kid’s words, and point to the door once it is open', () => {
    const spec = generateGame(form);
    expect(friendLine('Sprout', spec, 0, false)).toBe('Sprout: Grab all the gears and the door will open!');
    expect(friendLine('Sprout', spec, 1, false)).toBe('Sprout: Watch out for the chompers!');
    expect(friendLine('Sprout', spec, 2, false)).toBe('Sprout: Go, Bolt, go! I believe in you!');
    expect(friendLine('Sprout', spec, 0, true)).toBe('Sprout: You got them all! Run for the door!');
  });
});

describe('every generated game can be won', () => {
  // Thousands of random stories, all three difficulties: in every level, every item and then the exit can be
  // reached from the start, and stepping that route through the engine (baddies aside) finishes the game.
  it('across 3,000 generated games', () => {
    const r = new Mulberry32(2026);
    const words = ['robot', 'cave', 'star', 'dragon', 'gear', 'moon', 'cat', 'jumps', 'runs', 'finds', 'home'];
    let levels = 0;
    for (let n = 0; n < 3000; n++) {
      const sentence = () => Array.from({ length: 3 + r.nextInt(5) }, () => words[r.nextInt(words.length)]).join(' ') + '.';
      const g = generateGame({
        title: `Game ${n}`, heroName: 'Hero', villain: 'baddies', collectible: 'stars',
        difficulty: (['easy', 'normal', 'hard'] as const)[n % 3],
        story: Array.from({ length: r.nextInt(7) }, sentence).join(' '),
      });
      const s = calm(g);
      for (let i = 0; i < g.levels.length; i++) {
        play(s);
        const last = clearLevel(s).at(-1);
        expect(last?.type).toBe(i === g.levels.length - 1 ? 'gameComplete' : 'levelComplete');
        s.continue();
        levels++;
      }
    }
    expect(levels).toBeGreaterThan(9000);
  });
});
