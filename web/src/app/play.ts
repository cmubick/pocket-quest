// The play screen: draws a GameSession on a canvas and feeds it keys, the on-screen pad and swipes.
import { MAP_H, MAP_W, friendIndex, type Pos } from '../core/generator.ts';
import { GameSession, friendLine, type Dir, type GameEvent } from '../core/rules.ts';
import { TILE } from '../art/pixels.ts';
import { h } from './dom.ts';
import type { Sprite, Sprites } from './images.ts';
import type { Playable } from './save.ts';

const KEYS: Record<string, Dir> = {
  ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right',
  w: 'up', s: 'down', a: 'left', d: 'right', W: 'up', S: 'down', A: 'left', D: 'right',
};
/** How far a finger travels on the map before it counts as a swipe, in CSS pixels (as on iOS). */
const SWIPE_PX = 22;
const SPEECH_MS = 3000;

export interface PlayOptions {
  onSave(): void;
  onEdit(): void;
}

export function playScreen(game: Playable, sprites: Sprites, opts: PlayOptions): { el: HTMLElement; stop(): void } {
  let session = new GameSession(game.spec, game.friendNames.length);

  const canvas = h('canvas', { className: 'map', width: MAP_W * TILE, height: MAP_H * TILE });
  const ctx = canvas.getContext('2d')!;
  ctx.imageSmoothingEnabled = false;
  const hud = h('div', { className: 'hud' });
  const speech = h('div', { className: 'speech hidden', role: 'status' });
  const card = h('div', { className: 'card hidden' });
  const stage = h('div', { className: 'stage' }, canvas, speech, card);
  const pad = h('div', { className: 'pad', ariaLabel: 'Arrows' });
  const save = h('button', { className: 'secondary', textContent: 'Save game' });
  const edit = h('button', { className: 'secondary', textContent: 'Change my game' });
  save.onclick = () => opts.onSave();
  edit.onclick = () => opts.onEdit();
  const el = h('section', { className: 'play' },
    hud,
    h('div', { className: 'arena' }, stage, h('div', { className: 'side' }, pad, h('div', { className: 'row' }, save, edit))),
  );

  // Input: the most recent direction still held wins.
  const held: Dir[] = [];
  const press = (d: Dir) => {
    const i = held.indexOf(d);
    if (i >= 0) held.splice(i, 1);
    held.push(d);
    handle(session.hold(d));
  };
  const release = (d: Dir) => {
    const i = held.indexOf(d);
    if (i >= 0) held.splice(i, 1);
    handle(session.hold(held.at(-1) ?? null));
  };

  for (const [d, label] of [['up', '▲'], ['left', '◀'], ['right', '▶'], ['down', '▼']] as const) {
    const b = h('button', { className: `pad-${d}`, textContent: label, ariaLabel: d });
    b.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      b.setPointerCapture(e.pointerId);
      press(d);
    });
    for (const ev of ['pointerup', 'pointercancel', 'lostpointercapture']) b.addEventListener(ev, () => release(d));
    b.addEventListener('contextmenu', (e) => e.preventDefault());
    pad.append(b);
  }

  // Swipes on the map: past SWIPE_PX the hero steps that way; keep the finger down to keep walking, turn to turn.
  let anchor: { x: number; y: number } | null = null;
  let swipe: Dir | null = null;
  canvas.addEventListener('pointerdown', (e) => {
    if (e.pointerType === 'mouse') return;
    canvas.setPointerCapture(e.pointerId);
    anchor = { x: e.clientX, y: e.clientY };
  });
  canvas.addEventListener('pointermove', (e) => {
    if (!anchor) return;
    const dx = e.clientX - anchor.x, dy = e.clientY - anchor.y;
    if (Math.max(Math.abs(dx), Math.abs(dy)) < SWIPE_PX) return;
    const d: Dir = Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 'right' : 'left') : dy > 0 ? 'down' : 'up';
    anchor = { x: e.clientX, y: e.clientY };
    if (d !== swipe) {
      if (swipe) release(swipe);
      swipe = d;
      press(d);
    }
  });
  const endSwipe = () => {
    anchor = null;
    if (swipe) release(swipe);
    swipe = null;
  };
  canvas.addEventListener('pointerup', endSwipe);
  canvas.addEventListener('pointercancel', endSwipe);

  const onKeyDown = (e: KeyboardEvent) => {
    if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return;
    const d = KEYS[e.key];
    if (d) {
      e.preventDefault();
      if (!e.repeat) press(d);
    } else if ((e.key === 'Enter' || e.key === ' ') && !card.classList.contains('hidden')) {
      e.preventDefault();
      next();
    }
  };
  const onKeyUp = (e: KeyboardEvent) => {
    const d = KEYS[e.key];
    if (d) release(d);
  };
  const onBlur = () => {
    held.length = 0;
    handle(session.hold(null));
  };
  window.addEventListener('keydown', onKeyDown);
  window.addEventListener('keyup', onKeyUp);
  window.addEventListener('blur', onBlur);

  // Story cards follow the session's phase.
  const { form } = game.spec;
  function showCard() {
    const s = session;
    let title = '', text = '', button = '';
    switch (s.phase) {
      case 'intro':
        title = s.levelIndex === 0 ? `${form.title}: ${s.level.name}` : s.level.name;
        text = s.level.intro;
        button = 'Play';
        break;
      case 'levelDone':
        title = 'You did it!';
        text = `${s.level.name} is done.`;
        button = 'Next chapter';
        break;
      case 'won':
        title = 'The end';
        text = s.spec.ending;
        button = 'Play again';
        break;
      case 'gameOver':
        title = 'Oh no!';
        text = `The ${form.villain} got ${form.heroName}.`;
        button = 'Try again';
        break;
      case 'playing':
        card.classList.add('hidden');
        return;
    }
    const b = h('button', { className: 'primary', textContent: button });
    b.onclick = next;
    card.replaceChildren(h('h2', { textContent: title }), h('p', { textContent: text }), b);
    card.classList.remove('hidden');
    b.focus({ preventScroll: true });
  }
  function next() {
    if (session.phase === 'won') session = new GameSession(game.spec, game.friendNames.length);
    else session.continue();
    held.length = 0;
    speechLeft = 0;
    showCard();
    updateHud();
  }

  let speechLeft = 0;
  function handle(events: GameEvent[]) {
    let changed = false;
    for (const e of events) {
      if (e.type === 'metFriend') {
        const name = game.friendNames[e.friend] ?? 'Friend';
        speech.textContent = friendLine(name, session.spec, session.levelIndex + e.slot, session.exitOpen);
        speechLeft = SPEECH_MS;
      }
      if (e.type !== 'moved' && e.type !== 'blocked') changed = true;
    }
    if (changed) {
      updateHud();
      if (session.phase !== 'playing') {
        held.length = 0;
        showCard();
      }
    }
  }

  function updateHud() {
    const s = session;
    hud.replaceChildren(
      h('span', { textContent: s.level.name }),
      h('span', { className: 'hearts', textContent: '♥'.repeat(Math.max(0, s.hearts)) + '♡'.repeat(Math.max(0, 3 - s.hearts)), ariaLabel: `${s.hearts} hearts` }),
      h('span', { textContent: `${form.collectible}: ${s.collected} / ${s.level.items.length}` }),
    );
  }

  function draw(now: number) {
    const s = session;
    const at = (sprite: Sprite, p: Pos, dy = 0) => ctx.drawImage(sprite, p.x * TILE, p.y * TILE + dy, TILE, TILE);
    for (let y = 0; y < MAP_H; y++) for (let x = 0; x < MAP_W; x++) at(s.level.map[y][x] === '#' ? sprites.wall : sprites.floor, { x, y });
    ctx.globalAlpha = s.exitOpen ? 1 : 0.35;
    at(sprites.goal, s.level.exit);
    ctx.globalAlpha = 1;
    const bob = Math.round(Math.sin(now / 250) * 3);
    for (const p of s.items) at(sprites.item, p, bob);
    s.friends.forEach((p, slot) => {
      const i = friendIndex(s.levelIndex, slot, Math.max(1, sprites.friends.length));
      if (sprites.friends[i]) at(sprites.friends[i], p);
    });
    s.enemies.forEach((p, i) => {
      // Baddies face the hero: drawn mirrored.
      ctx.save();
      ctx.translate((p.x + 1) * TILE, p.y * TILE);
      ctx.scale(-1, 1);
      ctx.drawImage(sprites.baddies[i % sprites.baddies.length], 0, 0, TILE, TILE);
      ctx.restore();
    });
    const blink = s.safeMs > 0 && s.phase === 'playing' && Math.floor(s.safeMs / 125) % 2 === 1;
    if (!blink) at(sprites.hero, s.hero);
  }

  let last = performance.now();
  let raf = 0;
  const loop = (now: number) => {
    const dt = Math.min(now - last, 250); // a paused tab doesn't fast-forward the baddies
    last = now;
    handle(session.tick(dt));
    if (speechLeft > 0) {
      speechLeft -= dt;
      speech.classList.toggle('hidden', speechLeft <= 0);
    }
    draw(now);
    raf = requestAnimationFrame(loop);
  };

  updateHud();
  showCard();
  raf = requestAnimationFrame(loop);

  return {
    el,
    stop() {
      cancelAnimationFrame(raf);
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('keyup', onKeyUp);
      window.removeEventListener('blur', onBlur);
    },
  };
}
