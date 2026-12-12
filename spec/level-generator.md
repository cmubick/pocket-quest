# Level generator (v1)

Input: the story form. Output: 3 or 4 levels, each a 16 × 12 grid with a start, an exit, items and enemies, plus chapter text.
Every step below is deterministic. Implementations must match `test-vectors/games.json` exactly.

## 1. Form

| Field | Type | Notes |
| --- | --- | --- |
| `title` | string | |
| `heroName` | string | |
| `villain` | string | What the baddies are called, plural ("chompers"). |
| `collectible` | string | Plural ("gears"). |
| `difficulty` | `easy` \| `normal` \| `hard` | |
| `story` | string | A few sentences. |

The app trims fields and fills defaults **before** generating; the generator uses the values as given.

## 2. Seed

```
seedText = title + "\n" + heroName + "\n" + villain + "\n" + collectible + "\n" + difficulty + "\n" + story
seed     = FNV-1a 32-bit over the UTF-8 bytes of seedText
           (h = 0x811c9dc5; for each byte b: h = (h XOR b) * 0x01000193 mod 2^32)
```

## 3. Random numbers (mulberry32)

State `a` is a uint32, starting at `seed`. Each call returns a double in [0, 1). All arithmetic is uint32 with wrap-around; `>>>` is a logical right shift.

```
a = a + 0x6D2B79F5
t = (a XOR (a >>> 15)) * (a OR 1)
t = (t + ((t XOR (t >>> 7)) * (t OR 61))) XOR t
return (t XOR (t >>> 14)) / 4294967296.0
```

`randInt(n)` means `floor(random() * n)`, computed in double precision.

## 4. Chapters

1. Replace every run of whitespace in `story` with one space.
2. Split after `.`, `!` or `?` when followed by whitespace. Trim each piece and drop empty ones. These are the *sentences*.
3. If there are more sentences than levels, the **last** sentence is removed and becomes the ending.
4. Level `i` (0-based) of `n` gets sentences `floor(i·S/n) ..< floor((i+1)·S/n)` joined with single spaces, where `S` is the number of sentences left.
5. An empty intro becomes `"<heroName> presses on."`. An empty ending becomes
   `"<heroName> gathered every <collectible> and the <villain> were no more. The end."`

## 5. Difficulty

| | levels | wall chance | items per level | enemies per level |
| --- | --- | --- | --- | --- |
| easy | 3 | 0.14 | 3 | 1, 1, 2 |
| normal | 3 | 0.18 | 4 | 1, 2, 3 |
| hard | 4 | 0.22 | 5 | 2, 3, 4, 5 |

## 6. One level

Levels are built in order with **one shared random stream**. For each level, repeat until accepted:

1. **Walls.** For `y` in 0..<12, then `x` in 0..<16: border cells are walls and draw **no** random number. Each inner cell draws `random()` and is a wall if the value is `< wall chance`.
2. **Start** is (1, 1). Force (1, 1), (2, 1) and (1, 2) open.
3. **Flood fill** from the start, breadth-first. Neighbours are visited in the order right (+1, 0), left (−1, 0), down (0, +1), up (0, −1). The result is the list of open cells in visit order, start first.
4. If fewer than 96 cells (half the grid) are reachable, go back to step 1 (the random stream carries on).
5. **Exit** is the last cell in the list.
6. **Pool** is the list without its first and last cells, keeping only cells with Manhattan distance from the start greater than 3.
7. **Shuffle** the pool: for `i` from `count − 1` down to 1, swap `pool[i]` with `pool[randInt(i + 1)]`.
8. **Enemies** are the first N cells of the pool whose distance from the start is at least 7.
9. **Items** are the first M cells of the pool that are not enemies.

The level is named `"Chapter <i+1>"`.

## 7. Friends

Friends are placed **after** the levels, with their own random stream, so adding or removing friends never changes
walls, items or enemies. Up to 3 friends stand in each level (`F = min(friends, 3)`).

1. Start a new mulberry32 stream at `seed XOR 0xF12ED5`.
2. For each level in order: take the flood-fill list (§6 step 3), and remove the exit, items, enemies, and any cell with Manhattan distance ≤ 2 from the start.
3. Shuffle it as in §6 step 7, and take the first `F` cells.

Friends take turns: slot `j` of level `i` is friend number `(i·3 + j) mod friends`, in cast order.
