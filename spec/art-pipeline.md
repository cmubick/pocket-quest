# Art pipeline (v1)

A game's art comes from up to 6 photos. Every character found in them joins one **cast**, and the kid gives each
character a role: hero (exactly one), baddie, friend, or not playing. A game has at most 8 playing characters.
Characters can be anything: drawings on paper, toys, pets, objects, or people.

Everything after the cut-out mask is the same on every platform. How the masks are found is up to each platform:

| Platform | Cut-out |
| --- | --- |
| iOS | Vision person instance masks (one character per person, up to 4 per photo), then Vision foreground instance masks for everything else, with person pixels removed. Drawings on paper and anything Vision misses use the built-in segmenter below. |
| Android | ML Kit subject segmentation, plus the built-in segmenter |
| Web | The built-in segmenter |

All of it runs on the device. There is no face recognition, and nothing about a person is kept except their sprite.
At most 6 characters are taken from one photo. Specks smaller than 15% of the biggest character are dropped.

## Built-in segmenter (`PocketQuestKit/Segmenter.swift`)

Works on a copy of the photo shrunk to 256 px on its longest side.

1. **Paper check.** The photo is a drawing on paper if its border pixels average luminance > 160 and saturation < 0.2.
2. **Background model.** For each row, sample colours from the left and right edges. Also cluster all border pixels into 6 colours.
3. **Distance.** Compare each pixel with the background by chroma, then brightness. Lighter-than-background counts fully. Darker counts only a little, because it is usually a shadow. On paper, darker counts fully, because pen lines are dark.
4. **Threshold.** Use Otsu's method, clamped to 0.20–0.28. Clean the mask with one opening, then one closing.
5. **Keep a blob** only if it holds at least 4 pixels that are clearly unlike every border colour.
6. **On paper, fill holes.** Anything the background can't reach from the border joins the character, so outline-only drawings become solid.
7. **Group** blobs within about 3% of the image (a figure's limbs and body) and keep groups that are at least 0.4% of the image, at most 70% of its width and at least 8% of its height.

## Character sprite

Input: one photo's RGBA pixels and a mask cropped to the character's bounding box.

1. **White balance** per photo: take the least saturated third of all characters' pixels in that photo and remove their colour cast. Gains are clamped to 0.6–1.6, and nothing changes when even those pixels are strongly coloured (saturation ≥ 0.45).
2. **Erode** the mask by max(1, size/100) px to drop edge flecks of background.
3. **Tile size** is 64 × 64. Leave 1 px of padding, so the character fits in 62 × 62 keeping its aspect ratio, centred horizontally and standing on the bottom edge.
4. **Shrink** by averaging only character pixels in each output cell. A cell is transparent if under 35% of its source pixels are character.
5. **Punch** each colour: near-greys (saturation < 0.3) are pulled toward true grey, other colours get 1.3× more saturated, and contrast rises slightly. See `punch()`.
6. **Palette.** k-means with 16 colours over the punched character pixels. Snap every sprite pixel to its nearest palette colour.
7. **Outline.** Every transparent pixel next to (4-neighbour) a solid one becomes the darkest palette colour × 0.45.

Baddies are drawn mirrored, facing the hero. Enemies take turns using the baddie sprites, so every baddie appears.
With no baddies, the hero's mirror image plays the baddie.

## Tiles and items

* **Floor** comes from the bottom strip (82–100% of the height) of the photo the hero came from, snapped to a 5-colour background palette darkened to 80%.
* **Wall** comes from the top strip (2–30%) of the same photo, darkened to 55%, with brick mortar lines every 16 px.
* **Items and the exit door** are 12 × 12 templates scaled 5× and painted with the playing characters' colours.

Exact pixels may differ between platforms because the masks differ. Sprites are checked by eye against the golden photos, not byte for byte.
