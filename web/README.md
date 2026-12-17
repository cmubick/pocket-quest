# Pocket Quest for the web

The web version of Pocket Quest: type a story, get a little game generated from it, and play it in the browser.
It follows the shared contract in [`../spec/`](../spec/). Where this code and the spec disagree, the spec wins.

## Run it

```sh
cd web
npm ci              # skip if node_modules is already there
npm run dev         # http://localhost:5173
npm test            # every rule, headless in Node
npm run typecheck
npm run build       # static site in dist/ (open with `npm run preview`)
```

Play with the arrow keys or WASD, the on-screen pad, or swipes on the map. Enter or Space closes a story card.

## Constraints

* **Runs offline** on Linux with Node 22 and Chrome. Nothing is fetched at runtime: no fonts, images or scripts from
  the network. All art is drawn in code.
* **Few, mainstream dependencies.** Dev-only: Vite, TypeScript, Vitest and `@types/node`. No UI framework, and no
  runtime dependencies. The lockfile is committed.
* **Works from a copy with `node_modules` included**, with no install step. Vite and Vitest ship native binaries
  for each platform, so make that copy on Linux x64.
* **Every rule is testable headless.** Everything under `src/core/` and `src/art/` is pure TypeScript with no DOM,
  so tests prove it in Node without a browser. The game engine has no clock of its own: it is stepped with
  `tick(ms)`.
* **No sound.**
* **No photos of people, and no image files in the repo.** Test fixtures and the sample cast are drawn in code.

## Layout

| Path | What's in it | Spec |
| --- | --- | --- |
| `src/core/random.ts` | FNV-1a seed and the mulberry32 stream | [level-generator.md](../spec/level-generator.md) §2–3 |
| `src/core/generator.ts` | Chapters, difficulty, levels, friend placement | [level-generator.md](../spec/level-generator.md) |
| `src/core/form.ts` | Trimming the form and filling defaults before generating | level-generator.md §1 |
| `src/core/rules.ts` | `GameSession`: moving, items, baddies, hearts, friends, story-card phases | [game-rules.md](../spec/game-rules.md) |
| `src/core/zip.ts`, `png.ts`, `gamefile.ts` | Reading and writing `.pocketquest` files | [game-format.md](../spec/game-format.md) |
| `src/art/` | The sample cast and world tiles, drawn in code at 64×64 with a 1 px outline | [art-pipeline.md](../spec/art-pipeline.md) (sprite size and outline only) |
| `src/app/` | The page: the form, the canvas, input, saving and opening files (browser only) | |
| `tests/` | Vitest suites. They read `../spec/test-vectors/` directly. | |

## What the tests prove

* `spec/test-vectors/random.json` and `games.json` are reproduced exactly (hashes, random streams, sentences,
  seeds, every map, start, exit, item and enemy).
* Every level of 3,000 generated games (all three difficulties) is won by stepping the engine: each item and then
  the exit are reachable, and reaching them finishes the level and then the game.
* Baddie moves match the spec rule, step for step, on the session's own random stream.
* Hearts, the 1.5 s safety after a hit and at the start of a level, game over, and "Try again".
* Holding a direction: one step at once, again after 250 ms, then every 140 ms.
* Friends never change walls, items or baddies, and stand only on free cells away from the start.
* `.pocketquest` files round-trip, refuse newer formats, ignore unknown keys, and open early files with no cast.
  The PNG writer stores exactly the pixels it was given.

## Next milestones

1. Cut out characters from pictures with the built-in segmenter ([art-pipeline.md](../spec/art-pipeline.md)),
   and make sprites, tiles, items and the door from them.
2. Cast roles: hero, baddie, friend or not playing, for any number of characters (up to 8 playing).
3. The shelf: keep made games in the browser and open them again.
4. Portrait phones: draw the map turned a quarter, as game-rules.md asks.
