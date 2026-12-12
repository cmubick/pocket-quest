# `.pocketquest` game file (format 1)

A game is saved as one zip file with the extension `.pocketquest`. Entries are stored, not compressed.

```
manifest.json
sprites/item.png          64×64 RGBA
sprites/goal.png          64×64 RGBA
sprites/floor.png         64×64 RGBA
sprites/wall.png          64×64 RGBA
sprites/cast/<id>.png     64×64 RGBA, one per cast member
```

`manifest.json`:

```json
{
  "format": 1,
  "id": "6F1C2A4E-…",
  "createdAt": "2026-12-12T18:40:00Z",
  "form": { "title": "…", "heroName": "…", "villain": "…", "collectible": "…", "difficulty": "easy", "story": "…" },
  "seed": 3288795051,
  "generator": 1,
  "cast": [
    { "id": "p0c0", "name": "Bolt", "role": "hero" },
    { "id": "p1c0", "name": "Chomper", "role": "baddie" },
    { "id": "p1c1", "name": "Pip", "role": "friend" }
  ]
}
```

* `cast` lists the playing characters in the order the kid saw them. `role` is `hero`, `baddie` or `friend`; there is exactly one hero. Characters the kid left out are not saved.
* `form.heroName` is the hero's name and `form.villain` is the baddies' names joined with ", ". Blank names keep the defaults "Hero" and "baddies". The seed is built from the form, so renaming characters changes the levels.
* Levels are **not** stored: they are rebuilt from `form` with generator version `generator` (see `level-generator.md`).
  Friend positions are rebuilt too (§7 there).

Rules:

* A reader must refuse a file whose `format` is newer than it understands, and say the app needs updating.
* Original photos are never stored in the file. Sprites made from people stay on the device; any future sharing feature needs a parent's OK before they leave it.
* Unknown keys must be ignored, so later versions can add fields.
* Early test files with no `cast` carry `sprites/hero.png` and `sprites/enemy.png` instead. Readers should still open them.
