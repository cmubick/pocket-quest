// The rules of play, per spec/game-rules.md. Pure state with no DOM and no clock of its own:
// the page calls `tick(ms)` with elapsed time and draws what it sees, and tests step it the same way.
import { Mulberry32 } from './random.ts';
import { type GameSpec, type Level, type Pos, distance, friendIndex, isOpen, placeFriends, samePos } from './generator.ts';

export type Dir = 'right' | 'left' | 'down' | 'up';
/** The fixed order used for ties and for listing open directions. */
export const DIRS: readonly Dir[] = ['right', 'left', 'down', 'up'];
export const DELTA: Record<Dir, Pos> = {
  right: { x: 1, y: 0 },
  left: { x: -1, y: 0 },
  down: { x: 0, y: 1 },
  up: { x: 0, y: -1 },
};

export const STARTING_HEARTS = 3;
/** Holding a direction keeps walking after this long… */
export const HOLD_DELAY_MS = 250;
/** …one step this often. */
export const WALK_STEP_MS = 140;
/** Safety after a hit and at the start of each level. */
export const SAFE_MS = 1500;
export const BADDIE_STEP_MS = { easy: 650, normal: 480, hard: 360 } as const;

/**
 * Where the game is. Every level starts with its story card (`intro`); `levelDone` shows "You did it!";
 * `won` shows the ending; `gameOver` shows "Oh no!". Only `playing` moves anything.
 */
export type Phase = 'intro' | 'playing' | 'levelDone' | 'won' | 'gameOver';

export type GameEvent =
  | { type: 'moved' }
  | { type: 'blocked' }
  | { type: 'collected'; remaining: number }
  | { type: 'exitOpened' }
  | { type: 'metFriend'; slot: number; friend: number }
  | { type: 'hurt'; heartsLeft: number }
  | { type: 'levelComplete' }
  | { type: 'gameComplete' }
  | { type: 'gameOver' };

export class GameSession {
  readonly spec: GameSpec;
  /** Number of friends in the cast. */
  readonly friendCount: number;
  /** Where friends stand in each level (generator §7). */
  readonly friendPositions: Pos[][];

  phase: Phase = 'intro';
  levelIndex = 0;
  hero: Pos = { x: 1, y: 1 };
  items: Pos[] = [];
  enemies: Pos[] = [];
  hearts = STARTING_HEARTS;
  collected = 0;
  /** Milliseconds of safety left (the hero blinks while this is above zero). */
  safeMs = 0;

  private rng: Mulberry32;
  private held: Dir | null = null;
  private nextWalkMs = 0;
  private nextBaddieMs = 0;

  constructor(spec: GameSpec, friends = 0) {
    this.spec = spec;
    this.friendCount = friends;
    this.friendPositions = placeFriends(spec, friends);
    this.rng = new Mulberry32((spec.seed ^ 0x5eed) >>> 0);
    this.loadLevel(0);
  }

  get level(): Level {
    return this.spec.levels[this.levelIndex];
  }
  get friends(): Pos[] {
    return this.friendPositions[this.levelIndex] ?? [];
  }
  get exitOpen(): boolean {
    return this.items.length === 0;
  }
  get isLastLevel(): boolean {
    return this.levelIndex === this.spec.levels.length - 1;
  }
  get heldDirection(): Dir | null {
    return this.held;
  }
  get baddieStepMs(): number {
    return BADDIE_STEP_MS[this.spec.form.difficulty];
  }

  /** Close the story card on screen: start the level, go on to the next one, or try again. */
  continue(): GameEvent[] {
    switch (this.phase) {
      case 'intro':
        this.phase = 'playing';
        this.safeMs = SAFE_MS;
        this.nextBaddieMs = this.baddieStepMs;
        return [];
      case 'levelDone':
        this.loadLevel(this.levelIndex + 1);
        return [];
      case 'gameOver':
        this.hearts = STARTING_HEARTS;
        this.loadLevel(this.levelIndex);
        return [];
      default:
        return [];
    }
  }

  /**
   * A direction is pressed (key, pad or swipe), or let go with `null`. A new direction steps at once; holding it
   * keeps walking after 250 ms, one step every 140 ms. Turning while held steps the new way at once.
   */
  hold(d: Dir | null): GameEvent[] {
    if (this.phase !== 'playing') {
      this.held = null;
      return [];
    }
    if (d === this.held) return [];
    this.held = d;
    if (d === null) return [];
    this.nextWalkMs = HOLD_DELAY_MS;
    return this.step(d);
  }

  /** Let `ms` milliseconds pass: walking, baddies and safety, in the order they fall due. */
  tick(ms: number): GameEvent[] {
    const events: GameEvent[] = [];
    let left = ms;
    while (this.phase === 'playing' && left > 0) {
      const walkDue = this.held ? this.nextWalkMs : Infinity;
      const safeDue = this.safeMs > 0 ? this.safeMs : Infinity;
      const dt = Math.min(left, walkDue, this.nextBaddieMs, safeDue);
      left -= dt;
      this.nextWalkMs -= dt;
      this.nextBaddieMs -= dt;
      if (this.safeMs > 0) this.safeMs = Math.max(0, this.safeMs - dt);

      if (this.held && this.nextWalkMs <= 0) {
        this.nextWalkMs = WALK_STEP_MS;
        events.push(...this.step(this.held));
        if (this.phase !== 'playing') break;
      }
      if (this.nextBaddieMs <= 0) {
        this.nextBaddieMs = this.baddieStepMs;
        this.moveBaddies();
      }
      events.push(...this.checkHit());
    }
    return events;
  }

  /** The hero tries to step one cell. */
  step(d: Dir): GameEvent[] {
    if (this.phase !== 'playing') return [];
    const next = { x: this.hero.x + DELTA[d].x, y: this.hero.y + DELTA[d].y };
    if (!isOpen(this.level.map, next)) return [{ type: 'blocked' }];
    this.hero = next;
    const events: GameEvent[] = [{ type: 'moved' }];
    const i = this.items.findIndex((p) => samePos(p, next));
    if (i >= 0) {
      this.items.splice(i, 1);
      this.collected++;
      events.push({ type: 'collected', remaining: this.items.length });
      if (this.items.length === 0) events.push({ type: 'exitOpened' });
    }
    const slot = this.friends.findIndex((p) => samePos(p, next));
    if (slot >= 0) events.push({ type: 'metFriend', slot, friend: friendIndex(this.levelIndex, slot, this.friendCount) });
    if (samePos(next, this.level.exit) && this.exitOpen) {
      this.held = null;
      if (this.isLastLevel) {
        this.phase = 'won';
        events.push({ type: 'gameComplete' });
      } else {
        this.phase = 'levelDone';
        events.push({ type: 'levelComplete' });
      }
      return events;
    }
    events.push(...this.checkHit());
    return events;
  }

  /**
   * Every baddie takes one step: a random open direction, but when `random() < 0.5` the open direction that ends
   * closest to the hero (ties go to the first in right, left, down, up).
   */
  moveBaddies(): void {
    const map = this.level.map;
    this.enemies = this.enemies.map((e) => {
      const open = DIRS.filter((d) => isOpen(map, { x: e.x + DELTA[d].x, y: e.y + DELTA[d].y }));
      if (open.length === 0) return e;
      let d = open[this.rng.nextInt(open.length)];
      if (this.rng.next() < 0.5) {
        let best = Infinity;
        for (const o of open) {
          const dist = distance({ x: e.x + DELTA[o].x, y: e.y + DELTA[o].y }, this.hero);
          if (dist < best) {
            best = dist;
            d = o;
          }
        }
      }
      return { x: e.x + DELTA[d].x, y: e.y + DELTA[d].y };
    });
  }

  /** A baddie on the hero's cell, outside the safe time, costs a heart and sends the hero back to the start. */
  private checkHit(): GameEvent[] {
    if (this.phase !== 'playing' || this.safeMs > 0) return [];
    if (!this.enemies.some((e) => samePos(e, this.hero))) return [];
    this.hearts--;
    this.held = null;
    if (this.hearts <= 0) {
      this.phase = 'gameOver';
      return [{ type: 'gameOver' }];
    }
    this.hero = { ...this.level.start };
    this.safeMs = SAFE_MS;
    return [{ type: 'hurt', heartsLeft: this.hearts }];
  }

  private loadLevel(i: number): void {
    this.levelIndex = i;
    this.phase = 'intro';
    this.hero = { ...this.level.start };
    this.items = this.level.items.map((p) => ({ ...p }));
    this.enemies = this.level.enemies.map((p) => ({ ...p }));
    this.collected = 0;
    this.held = null;
    this.safeMs = 0;
  }
}

/**
 * What a friend says when the hero steps onto them. The spec asks for a hint in the kid's own words; the exact
 * lines follow the iOS app (PocketQuestKit/Cast.swift) until the spec pins them down.
 */
export function friendLine(friend: string, spec: GameSpec, level: number, exitOpen: boolean): string {
  const f = spec.form;
  if (exitOpen) return `${friend}: You got them all! Run for the door!`;
  const lines = [
    `${friend}: Grab all the ${f.collectible} and the door will open!`,
    `${friend}: Watch out for the ${f.villain}!`,
    `${friend}: Go, ${f.heroName}, go! I believe in you!`,
    `${friend}: I'll keep a lookout. You find the ${f.collectible}!`,
  ];
  return lines[level % lines.length];
}
