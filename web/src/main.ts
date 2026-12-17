import './style.css';
import { sampleArt } from './art/sample-cast.ts';
import { cleanForm, FORM_DEFAULTS } from './core/form.ts';
import { DIFFICULTIES, type Difficulty, type GameForm } from './core/generator.ts';
import { GameFileError, timestamp } from './core/gamefile.ts';
import { h } from './app/dom.ts';
import { imgToCanvas, loadSprites } from './app/images.ts';
import { playScreen } from './app/play.ts';
import { buildGameFile, openGameFile } from './app/save.ts';

const app = document.querySelector<HTMLDivElement>('#app')!;
const art = sampleArt();

const EXAMPLE_STORY =
  'The chompers stole all the stars from Robot Town. Our hero has to sneak into their caves to get them back. ' +
  'The last cave is the darkest. Everyone in Robot Town throws a big party!';

let stopPlaying: (() => void) | undefined;
/** The last form used, so "Change my game" comes back to it. */
let lastForm: GameForm | undefined;

function show(...kids: Node[]) {
  stopPlaying?.();
  stopPlaying = undefined;
  app.replaceChildren(h('header', {}, h('h1', { textContent: 'Pocket Quest' })), ...kids);
}

function makeScreen(message = '') {
  const field = (label: string, input: HTMLElement) => h('label', { className: 'field' }, h('span', { textContent: label }), input);
  const f = lastForm;
  const title = h('input', { name: 'title', value: f?.title ?? '', placeholder: FORM_DEFAULTS.title, maxLength: 40 });
  const hero = h('input', { name: 'heroName', value: f?.heroName ?? '', placeholder: FORM_DEFAULTS.heroName, maxLength: 20 });
  const villain = h('input', { name: 'villain', value: f?.villain ?? '', placeholder: FORM_DEFAULTS.villain, maxLength: 20 });
  const item = h('input', { name: 'collectible', value: f?.collectible ?? '', placeholder: FORM_DEFAULTS.collectible, maxLength: 20 });
  const story = h('textarea', { name: 'story', rows: 5, value: f?.story ?? EXAMPLE_STORY });
  let difficulty: Difficulty = f?.difficulty ?? 'easy';
  const labels: Record<Difficulty, string> = { easy: 'Easy', normal: 'Medium', hard: 'Hard' };
  const chips = DIFFICULTIES.map((d) => {
    const b = h('button', { type: 'button', className: 'chip' + (d === difficulty ? ' on' : ''), textContent: labels[d] });
    b.setAttribute('aria-pressed', String(d === difficulty));
    b.onclick = () => {
      difficulty = d;
      for (const c of chips) {
        c.classList.toggle('on', c === b);
        c.setAttribute('aria-pressed', String(c === b));
      }
    };
    return b;
  });

  const cast = h('div', { className: 'cast' },
    ...[
      ['Hero', art.hero],
      ['Baddie', art.baddies[0]],
      [art.friends[0].name, art.friends[0].sprite],
    ].map(([label, img]) => {
      const c = imgToCanvas(img as typeof art.hero);
      c.className = 'sprite';
      return h('figure', {}, c, h('figcaption', { textContent: label as string }));
    }),
  );

  const form = h('form', { className: 'make' },
    h('h2', { textContent: 'Make your game' }),
    message ? h('p', { className: 'warn', textContent: message }) : '',
    h('div', { className: 'field' }, h('span', { textContent: 'Your characters' }), cast,
      h('small', { textContent: 'A sample cast for now. Characters from your own pictures come next.' })),
    h('div', { className: 'grid' },
      field('Game name', title), field("Hero's name", hero),
      field('Baddies are called', villain), field('Things to collect', item)),
    h('div', { className: 'field' }, h('span', { textContent: 'How hard?' }), h('div', { className: 'row' }, ...chips)),
    field('Your story (a few sentences)', story),
    h('div', { className: 'row' },
      h('button', { type: 'submit', className: 'primary', textContent: 'Make my game!' }),
      openButton()),
  );
  form.onsubmit = (e) => {
    e.preventDefault();
    const clean = cleanForm({
      title: title.value, heroName: hero.value, villain: villain.value, collectible: item.value, difficulty, story: story.value,
    });
    lastForm = clean;
    const data = buildGameFile(clean, art, crypto.randomUUID().toUpperCase(), timestamp(new Date()));
    void play(data);
  };
  show(form);
}

function openButton() {
  const input = h('input', { type: 'file', accept: '.pocketquest', className: 'hidden' });
  input.onchange = async () => {
    const file = input.files?.[0];
    if (file) await play(new Uint8Array(await file.arrayBuffer()));
  };
  return h('label', { className: 'secondary' }, input, 'Open a saved game');
}

async function play(data: Uint8Array) {
  let game;
  try {
    game = openGameFile(data);
  } catch (e) {
    return makeScreen(e instanceof GameFileError ? e.message : "That file couldn't be opened.");
  }
  lastForm = game.spec.form;
  let sprites;
  try {
    sprites = await loadSprites(game);
  } catch {
    return makeScreen("That game's pictures couldn't be read.");
  }
  const screen = playScreen(game, sprites, {
    onSave: () => download(data, game.spec.form.title),
    onEdit: () => makeScreen(),
  });
  show(screen.el);
  stopPlaying = screen.stop;
}

function download(data: Uint8Array, title: string) {
  const name = (title.replace(/[^\p{L}\p{N} _-]+/gu, '').trim() || 'game') + '.pocketquest';
  const url = URL.createObjectURL(new Blob([data as Uint8Array<ArrayBuffer>], { type: 'application/zip' }));
  const a = h('a', { href: url, download: name });
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

makeScreen();
