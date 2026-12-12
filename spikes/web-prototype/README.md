# Pocket Quest web prototype (throwaway spike)

> This was a quick test of the art pipeline, built before the requirements were agreed. It is not the web app. It is kept as the reference implementation for `spec/test-vectors` and as a starting point for the real web version.

Turn a photo of your toys into a little game you can play.

A kid snaps a photo of their toys (LEGO creatures, action figures, plushies) on a table, taps which one is the hero, writes a few sentences of story, and gets a playable top-down adventure starring their own toys as pixel art.

## How it works

1. **Photo → creatures** (`src/art/segment.ts`). The edges of a toy photo are almost always background, so we learn the background colours from the photo's left and right edges, row by row, and mark every pixel that looks different. Blobs that are only slightly different (bright wood grain) are dropped unless they touch something clearly not background. Nearby blobs are grouped into creatures.
2. **Creatures → sprites** (`src/art/sprites.ts`). Each creature is shrunk to a 32×32 sprite using only its own pixels, snapped to a small palette, and outlined. The photo's background becomes the floor and wall tiles; the toys' colours paint the collectibles and the exit door.
3. **Form + story → levels** (`src/story/generate.ts`). The story is split into chapters, one per level, with the last sentence as the ending. Everything is seeded from the text, so the same story always builds the same game. Every level is checked to be winnable.
4. **Play** (`src/game/engine.ts`). Collect everything, dodge the baddies, reach the door. Arrow keys / WASD, or the on-screen pad on touch screens.

Everything runs in the browser; photos never leave the device.

## Develop

```sh
npm install
npm run dev        # http://localhost:5173
npm test           # unit tests
npm run build      # static site in dist/
```

Debug the art pipeline on real photos (writes PNGs you can look at):

```sh
npm run segment -- /tmp/out photo1.jpg photo2.jpg   # masks + boxes
npm run sprites -- /tmp/sheet.png photo.jpg 1       # sprite sheet, hero = creature 1
```

Put local test photos in `test-assets/` (git-ignored).

## Roadmap

- Let Claude turn the kid's story into richer levels, dialogue and item names.
- Let the kid fix a cut-out (tap to add/remove bits) when the background is busy.
- Multiple photos: more creatures, more baddie types.
- Share a finished game with a link.
