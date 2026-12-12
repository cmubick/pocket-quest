// Writes spec/test-vectors/*.json from this reference implementation.
// Every platform's tests must reproduce these files exactly.
// Usage: npx tsx tools/make-test-vectors.ts ../../spec/test-vectors
import { writeFileSync, mkdirSync } from 'node:fs';
import { generateGame, hash, rng, seedText, splitSentences, type GameForm } from '../src/story/generate';

const out = process.argv[2];
mkdirSync(out, { recursive: true });

const strings = ['', 'a', 'Pocket Quest', 'Robo\nBolt', 'héros 🦖'];
const hashes = strings.map((s) => ({ text: s, fnv1a32: hash(s) }));
const seeds = [0, 1, 42, 0xdeadbeef];
const randoms = seeds.map((seed) => {
  const r = rng(seed);
  return { seed, first10: Array.from({ length: 10 }, () => r()) };
});
writeFileSync(`${out}/random.json`, JSON.stringify({ hashes, randoms }, null, 2) + '\n');

const forms: GameForm[] = [
  { title: 'Robo Rescue', heroName: 'Bolt', villain: 'chompers', collectible: 'gears', difficulty: 'easy',
    story: 'The chompers stole all the gears from Robo Town. Bolt has to sneak into their caves to get them back. The last cave is the darkest. Bolt makes it home and everyone dances!' },
  { title: 'Robo Rescue', heroName: 'Bolt', villain: 'chompers', collectible: 'gears', difficulty: 'normal',
    story: 'The chompers stole all the gears from Robo Town. Bolt has to sneak into their caves to get them back. The last cave is the darkest. Bolt makes it home and everyone dances!' },
  { title: 'Dino Dash 🦖', heroName: 'Rexy', villain: 'space bugs', collectible: 'eggs', difficulty: 'hard',
    story: 'Rexy lost her eggs!   The space bugs took them to the moon.\nRexy builds a rocket. She flies fast. The bugs are sneaky? Rexy is sneakier. She brings every egg home.' },
  { title: 'Tiny', heroName: 'Pip', villain: 'crabs', collectible: 'shells', difficulty: 'easy', story: 'Pip goes on an adventure.' },
];
const games = forms.map((form) => {
  const g = generateGame(form);
  return {
    form,
    seedText: seedText(form),
    seed: g.seed,
    sentences: splitSentences(form.story),
    ending: g.ending,
    levels: g.levels.map((l) => ({
      name: l.name,
      intro: l.intro,
      map: l.map.map((row) => row.join('')),
      start: l.start,
      exit: l.exit,
      items: l.items,
      enemies: l.enemies,
    })),
  };
});
writeFileSync(`${out}/games.json`, JSON.stringify(games, null, 2) + '\n');
console.log('wrote', out);
