# Game rules (v1)

The rules live in `PocketQuestKit/GameSession.swift`. Each platform drives the clock and the drawing.

* The hero starts each level on the start cell with 3 hearts. Hearts carry over between levels.
* **Moving.** One cell per step. Walls block. Friends don't block anyone.
* **Controls.** On touch screens there are no buttons: a swipe moves one step at once. Keeping the finger down keeps walking that way after 250 ms, one step every 140 ms, and turning the finger turns the hero. Keyboards and controllers work the same way. Portrait screens draw the map turned a quarter so it fills the phone, and swipes follow what's on screen.
* **Items.** Stepping on an item collects it. When the last one is collected, the exit door opens.
* **Exit.** Stepping on the open exit finishes the level, or the game on the last level.
* **Baddies** step every 650 / 480 / 360 ms (easy / normal / hard). Each step uses the session's own stream, mulberry32 seeded with `seed XOR 0x5EED`. A baddie picks a random open direction (`randInt(count)`). Then `random() < 0.5` swaps that for the direction that ends closest to the hero; ties go to the first in the order right, left, down, up.
* **Getting caught.** A baddie on the hero's cell costs a heart and sends the hero back to the start. There is 1.5 s of safety after a hit and at the start of each level, shown by the hero blinking. No hearts left means game over. "Try again" restarts that level with 3 hearts.
* **Friends** stand still. Stepping onto one makes it say a hint that uses the kid's own words: what to collect, who the baddies are, or a cheer. Once the door is open, the friend points to the door.
* **Story cards.** Before each level comes its intro sentence(s), then "You did it!" after it. The ending sentence closes the game, and "Oh no!" appears on game over.
