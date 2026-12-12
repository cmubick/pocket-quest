import { TILE, type SpriteSheet, type SpriteName } from '../art/sprites';
import type { Img } from '../art/segment';
import { type GameSpec, type Level, type Pos, MAP_W, MAP_H, rng } from '../story/generate';

export function imgToCanvas(img: Img): HTMLCanvasElement {
  const c = document.createElement('canvas');
  c.width = img.width;
  c.height = img.height;
  c.getContext('2d')!.putImageData(new ImageData(new Uint8ClampedArray(img.data), img.width, img.height), 0, 0);
  return c;
}

type Dir = 'up' | 'down' | 'left' | 'right';
const DELTA: Record<Dir, [number, number]> = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] };
const KEYS: Record<string, Dir> = {
  ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right',
  w: 'up', s: 'down', a: 'left', d: 'right',
};

export interface GameCallbacks {
  /** Show a story card; resolve when the player taps to continue. */
  showCard(title: string, text: string, button: string): Promise<void>;
  onHud(hud: { level: string; hearts: number; got: number; need: number }): void;
}

const ENEMY_STEP_MS = { easy: 650, normal: 480, hard: 360 };

export class Game {
  private ctx: CanvasRenderingContext2D;
  private art: Record<SpriteName, HTMLCanvasElement>;
  private levelIndex = 0;
  private level!: Level;
  private hero!: Pos;
  private items: Pos[] = [];
  private enemies: Pos[] = [];
  private hearts = 3;
  private got = 0;
  private running = false;
  private held: Dir | null = null;
  private lastMove = 0;
  private lastEnemy = 0;
  private hurtUntil = 0;
  private rand: () => number;
  private raf = 0;
  private cleanup: (() => void)[] = [];

  private spec: GameSpec;
  private ui: GameCallbacks;

  constructor(canvas: HTMLCanvasElement, sheet: SpriteSheet, spec: GameSpec, ui: GameCallbacks) {
    this.spec = spec;
    this.ui = ui;
    canvas.width = MAP_W * TILE;
    canvas.height = MAP_H * TILE;
    this.ctx = canvas.getContext('2d')!;
    this.ctx.imageSmoothingEnabled = false;
    this.art = Object.fromEntries(Object.entries(sheet).map(([k, v]) => [k, imgToCanvas(v)])) as Record<SpriteName, HTMLCanvasElement>;
    this.rand = rng(spec.seed ^ 0x5eed);
  }

  async start() {
    const down = (e: KeyboardEvent) => {
      const d = KEYS[e.key] ?? KEYS[e.key.toLowerCase()];
      if (!d) return;
      e.preventDefault();
      if (this.held !== d) { this.held = d; this.lastMove = 0; }
    };
    const up = (e: KeyboardEvent) => {
      const d = KEYS[e.key] ?? KEYS[e.key.toLowerCase()];
      if (d && this.held === d) this.held = null;
    };
    window.addEventListener('keydown', down);
    window.addEventListener('keyup', up);
    this.cleanup.push(() => window.removeEventListener('keydown', down), () => window.removeEventListener('keyup', up));
    await this.ui.showCard(this.spec.form.title, `Starring ${this.spec.form.heroName}! Collect every ${this.spec.form.collectible}, dodge the ${this.spec.form.villain}, then find the door.`, "Let's go!");
    await this.loadLevel(0);
  }

  /** On-screen d-pad support. */
  press(d: Dir | null) {
    this.held = d;
    this.lastMove = 0;
  }

  stop() {
    this.running = false;
    cancelAnimationFrame(this.raf);
    this.cleanup.forEach((f) => f());
  }

  private async loadLevel(i: number) {
    this.running = false;
    this.levelIndex = i;
    this.level = this.spec.levels[i];
    this.hero = { ...this.level.start };
    this.items = this.level.items.map((p) => ({ ...p }));
    this.enemies = this.level.enemies.map((p) => ({ ...p }));
    this.got = 0;
    this.held = null;
    this.draw(performance.now());
    await this.ui.showCard(this.level.name, this.level.intro, 'Play');
    this.hud();
    this.running = true;
    this.lastEnemy = performance.now();
    this.hurtUntil = this.lastEnemy + 1500; // a moment of safety at the start
    this.loop();
  }

  private hud() {
    this.ui.onHud({ level: this.level.name, hearts: this.hearts, got: this.got, need: this.level.items.length });
  }

  private loop = () => {
    if (!this.running) return;
    const now = performance.now();
    if (this.held && now - this.lastMove > 140) {
      this.lastMove = now;
      this.tryMove(this.held);
    }
    if (now - this.lastEnemy > ENEMY_STEP_MS[this.spec.form.difficulty]) {
      this.lastEnemy = now;
      this.moveEnemies();
    }
    if (!this.running) return;
    this.checkHit(now);
    this.draw(now);
    this.raf = requestAnimationFrame(this.loop);
  };

  private open(x: number, y: number) {
    return this.level.map[y]?.[x] === '.';
  }

  private tryMove(d: Dir) {
    const [dx, dy] = DELTA[d];
    const nx = this.hero.x + dx, ny = this.hero.y + dy;
    if (!this.open(nx, ny)) return;
    this.hero = { x: nx, y: ny };
    const k = this.items.findIndex((p) => p.x === nx && p.y === ny);
    if (k >= 0) {
      this.items.splice(k, 1);
      this.got++;
      this.hud();
    }
    const ex = this.level.exit;
    if (nx === ex.x && ny === ex.y && this.items.length === 0) void this.win();
  }

  private moveEnemies() {
    for (const e of this.enemies) {
      const dirs = (Object.keys(DELTA) as Dir[]).filter((d) => this.open(e.x + DELTA[d][0], e.y + DELTA[d][1]));
      if (!dirs.length) continue;
      // Half the time step toward the hero, otherwise wander.
      let d = dirs[Math.floor(this.rand() * dirs.length)];
      if (this.rand() < 0.5) {
        const toward = dirs.sort((a, b) => this.distAfter(e, a) - this.distAfter(e, b))[0];
        d = toward;
      }
      e.x += DELTA[d][0];
      e.y += DELTA[d][1];
    }
  }

  private distAfter(e: Pos, d: Dir) {
    return Math.abs(e.x + DELTA[d][0] - this.hero.x) + Math.abs(e.y + DELTA[d][1] - this.hero.y);
  }

  private checkHit(now: number) {
    if (now < this.hurtUntil) return;
    if (!this.enemies.some((e) => e.x === this.hero.x && e.y === this.hero.y)) return;
    this.hearts--;
    this.hurtUntil = now + 1200;
    this.hud();
    if (this.hearts <= 0) void this.lose();
    else this.hero = { ...this.level.start };
  }

  private async win() {
    this.running = false;
    if (this.levelIndex + 1 < this.spec.levels.length) {
      await this.loadLevel(this.levelIndex + 1);
    } else {
      await this.ui.showCard('The End', this.spec.ending, 'Play again');
      this.hearts = 3;
      await this.loadLevel(0);
    }
  }

  private async lose() {
    this.running = false;
    await this.ui.showCard('Oh no!', `The ${this.spec.form.villain} got ${this.spec.form.heroName}. Try again?`, 'Try again');
    this.hearts = 3;
    await this.loadLevel(this.levelIndex);
  }

  private draw(now: number) {
    const { ctx, art } = this;
    for (let y = 0; y < MAP_H; y++) {
      for (let x = 0; x < MAP_W; x++) ctx.drawImage(this.level.map[y][x] === '#' ? art.wall : art.floor, x * TILE, y * TILE);
    }
    const ex = this.level.exit;
    ctx.globalAlpha = this.items.length ? 0.45 : 1;
    ctx.drawImage(art.goal, ex.x * TILE, ex.y * TILE);
    ctx.globalAlpha = 1;
    const bob = Math.sin(now / 200) * 2;
    for (const p of this.items) ctx.drawImage(art.item, p.x * TILE, p.y * TILE + bob);
    for (const e of this.enemies) ctx.drawImage(art.enemy, e.x * TILE, e.y * TILE);
    const blink = now < this.hurtUntil && Math.floor(now / 100) % 2 === 0;
    if (!blink) ctx.drawImage(art.hero, this.hero.x * TILE, this.hero.y * TILE);
  }
}
