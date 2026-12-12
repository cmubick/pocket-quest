# `.pocketquest` game file (format 1)

A game is saved as one zip file with the extension `.pocketquest`:

```
manifest.json
sprites/hero.png      32×32 RGBA
sprites/enemy.png     32×32 RGBA
sprites/item.png      32×32 RGBA
sprites/goal.png      32×32 RGBA
sprites/floor.png     32×32 RGBA
sprites/wall.png      32×32 RGBA
```

`manifest.json`:

```json
{
  "format": 1,
  "id": "6F1C2A4E-…",
  "createdAt": "2026-12-12T18:40:00Z",
  "form": { "title": "…", "heroName": "…", "villain": "…", "collectible": "…", "difficulty": "easy", "story": "…" },
  "seed": 3288795051,
  "generator": 1
}
```

Levels are **not** stored: they are rebuilt from `form` with generator version `generator` (see `level-generator.md`).
That keeps the file small and makes the generator spec the single source of truth.

Rules:

* A reader must refuse a file whose `format` is newer than it understands, and say the app needs updating.
* Original photos are never stored in the file.
* Unknown keys must be ignored, so later versions can add fields.
