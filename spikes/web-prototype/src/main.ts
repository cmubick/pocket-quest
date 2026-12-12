import './style.css';
import { findCreatures, type Analysis, type Img } from './art/segment';
import { buildSpriteSheet, creatureSprite, type SpriteSheet } from './art/sprites';
import { generateGame, type Difficulty } from './story/generate';
import { Game, imgToCanvas } from './game/engine';

const app = document.querySelector<HTMLDivElement>('#app')!;

interface State {
  analysis?: Analysis;
  photoUrl?: string;
  heroIndex: number;
  game?: Game;
}
const state: State = { heroIndex: 0 };

const h = <K extends keyof HTMLElementTagNameMap>(tag: K, props: Partial<HTMLElementTagNameMap[K]> & Record<string, unknown> = {}, ...kids: (Node | string)[]) => {
  const el = document.createElement(tag);
  Object.assign(el, props);
  el.append(...kids);
  return el;
};

function screen(...kids: Node[]) {
  state.game?.stop();
  state.game = undefined;
  app.replaceChildren(h('header', {}, h('h1', { textContent: 'Pocket Quest' })), ...kids);
}

function bigSprite(img: Img, scale = 4) {
  const c = imgToCanvas(img);
  c.className = 'pixel';
  c.style.width = `${img.width * scale}px`;
  return c;
}

/** Read a photo file into pixels, shrunk to a size that is quick to analyse. */
async function readPhoto(file: File): Promise<Img> {
  const bmp = await createImageBitmap(file, { imageOrientation: 'from-image' });
  const scale = Math.min(1, 960 / Math.max(bmp.width, bmp.height));
  const c = document.createElement('canvas');
  c.width = Math.round(bmp.width * scale);
  c.height = Math.round(bmp.height * scale);
  const ctx = c.getContext('2d')!;
  ctx.drawImage(bmp, 0, 0, c.width, c.height);
  const d = ctx.getImageData(0, 0, c.width, c.height);
  return { width: d.width, height: d.height, data: d.data };
}

// Step 1: photo
function stepPhoto(message = '') {
  const input = h('input', { type: 'file', accept: 'image/*', className: 'hidden' });
  const drop = h('label', { className: 'drop' }, input, h('div', { className: 'big', textContent: '📷' }), h('div', { textContent: 'Tap to add a photo of your toys' }), h('small', { textContent: 'Put them side by side on a plain table or floor.' }));
  const go = async (file?: File) => {
    if (!file) return;
    drop.classList.add('busy');
    drop.querySelector('div:nth-of-type(2)')!.textContent = 'Looking for your toys…';
    const img = await readPhoto(file);
    const analysis = findCreatures(img);
    if (analysis.creatures.length === 0) return stepPhoto("I couldn't spot any toys in that one. Try a photo with a plainer background.");
    if (state.photoUrl) URL.revokeObjectURL(state.photoUrl);
    state.photoUrl = URL.createObjectURL(file);
    state.analysis = analysis;
    state.heroIndex = 0;
    stepHero();
  };
  input.addEventListener('change', () => go(input.files?.[0]));
  drop.addEventListener('dragover', (e) => e.preventDefault());
  drop.addEventListener('drop', (e) => { e.preventDefault(); void go(e.dataTransfer?.files[0]); });
  screen(h('section', { className: 'step' }, h('h2', { textContent: '1. Show me your toys' }), message ? h('p', { className: 'warn', textContent: message }) : '', drop));
}

// Step 2: pick the hero
function stepHero() {
  const a = state.analysis!;
  const choices = a.creatures.map((c, i) => {
    const b = h('button', { className: 'pick' + (i === state.heroIndex ? ' on' : '') }, bigSprite(creatureSprite(a, c)));
    b.onclick = () => { state.heroIndex = i; stepHero(); };
    return b;
  });
  const single = a.creatures.length === 1;
  const next = h('button', { className: 'primary', textContent: 'Next →' });
  next.onclick = () => stepStory();
  const again = h('button', { className: 'link', textContent: 'Use a different photo' });
  again.onclick = () => stepPhoto();
  screen(
    h('section', { className: 'step' },
      h('h2', { textContent: single ? '2. Here is your hero!' : '2. Tap your hero' }),
      h('p', { textContent: single ? 'I found one toy. It will be the hero, and its twin will be the baddie.' : `I found ${a.creatures.length} toys. The hero is the one you play. The others are the baddies.` }),
      h('div', { className: 'picks' }, ...choices),
      h('div', { className: 'row' }, again, next),
    ),
  );
}

// Step 3: names + story
function stepStory() {
  const field = (label: string, input: HTMLInputElement | HTMLTextAreaElement) => h('label', { className: 'field' }, h('span', { textContent: label }), input);
  const title = h('input', { value: 'My Pocket Quest', maxLength: 40 });
  const hero = h('input', { value: 'Hero', maxLength: 20 });
  const villain = h('input', { value: 'monsters', maxLength: 20 });
  const item = h('input', { value: 'gems', maxLength: 20 });
  const story = h('textarea', { rows: 5, placeholder: 'The monsters stole all the gems from the robot city. Our hero has to sneak into their caves to get them back. The deepest cave is the scariest. In the end, the city throws a big party!' });
  let difficulty: Difficulty = 'easy';
  const diffs = (['easy', 'normal', 'hard'] as Difficulty[]).map((d) => {
    const b = h('button', { className: 'chip' + (d === difficulty ? ' on' : ''), textContent: { easy: '🙂 Easy', normal: '😬 Medium', hard: '😱 Hard' }[d] });
    b.onclick = () => { difficulty = d; diffs.forEach((x) => x.classList.toggle('on', x === b)); };
    return b;
  });
  const make = h('button', { className: 'primary', textContent: 'Make my game! ✨' });
  make.onclick = () => {
    const spec = generateGame({
      title: title.value.trim() || 'My Pocket Quest',
      heroName: hero.value.trim() || 'Hero',
      villain: villain.value.trim() || 'monsters',
      collectible: item.value.trim() || 'gems',
      difficulty,
      story: story.value.trim() || story.placeholder,
    });
    play(buildSpriteSheet(state.analysis!, state.heroIndex), spec);
  };
  const back = h('button', { className: 'link', textContent: '← Back' });
  back.onclick = () => stepHero();
  screen(
    h('section', { className: 'step' },
      h('h2', { textContent: '3. Tell your story' }),
      h('div', { className: 'grid' },
        field('Game name', title), field("Hero's name", hero),
        field('Baddies are called', villain), field('Things to collect', item)),
      h('div', { className: 'field' }, h('span', { textContent: 'How hard?' }), h('div', { className: 'row' }, ...diffs)),
      field('Your story (a few sentences)', story),
      h('div', { className: 'row' }, back, make),
    ),
  );
}

// Step 4: play
function play(sheet: SpriteSheet, spec: ReturnType<typeof generateGame>) {
  const canvas = h('canvas', { className: 'pixel game' });
  const hud = h('div', { className: 'hud' });
  const card = h('div', { className: 'card hidden' });
  const pad = h('div', { className: 'dpad' });
  const edit = h('button', { className: 'link', textContent: '✏️ Change my game' });
  edit.onclick = () => stepStory();
  screen(h('section', { className: 'play' }, hud, h('div', { className: 'stage' }, canvas, card), pad, edit));

  const game = new Game(canvas, sheet, spec, {
    showCard: (title, text, button) =>
      new Promise<void>((resolve) => {
        const b = h('button', { className: 'primary', textContent: button });
        card.replaceChildren(h('h2', { textContent: title }), h('p', { textContent: text }), b);
        card.classList.remove('hidden');
        const done = () => { card.classList.add('hidden'); window.removeEventListener('keydown', key); resolve(); };
        const key = (e: KeyboardEvent) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); done(); } };
        b.onclick = done;
        window.addEventListener('keydown', key);
        b.focus();
      }),
    onHud: ({ level, hearts, got, need }) => {
      hud.textContent = `${level}   ${'❤️'.repeat(hearts)}   ${spec.form.collectible}: ${got}/${need}`;
    },
  });
  for (const [d, label] of [['up', '▲'], ['left', '◀'], ['right', '▶'], ['down', '▼']] as const) {
    const b = h('button', { className: `pad-${d}`, textContent: label });
    b.addEventListener('pointerdown', (e) => { e.preventDefault(); game.press(d); });
    for (const ev of ['pointerup', 'pointerleave', 'pointercancel']) b.addEventListener(ev, () => game.press(null));
    pad.append(b);
  }
  state.game = game;
  void game.start();
}

stepPhoto();
