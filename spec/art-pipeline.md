# Art pipeline (v1)

Everything after the cut-out mask is the same on every platform. How the mask is found is up to each platform:

| Platform | Cut-out |
| --- | --- |
| iOS | Vision `VNGenerateForegroundInstanceMaskRequest` (iOS 17+), one instance per toy |
| Android | ML Kit subject segmentation |
| Web | Background model from the photo's edges (see `spikes/web-prototype/src/art/segment.ts`) |

## Toy sprite

Input: the photo's RGBA pixels and a mask (1 = toy) cropped to the toy's bounding box.

1. **Tile size** is 32 × 32. Leave 1 px of padding, so the toy fits in 30 × 30 keeping its aspect ratio, centred horizontally and standing on the bottom edge.
2. **Shrink** by averaging only toy pixels in each output cell. A cell is transparent if under 35% of its source pixels are toy.
3. **Punch** each colour: near-greys (saturation < 0.3) are pulled toward true grey, other colours get 1.3× more saturated, and contrast rises slightly. See `punch()` in the reference.
4. **Palette.** k-means with 10 colours over the punched toy pixels, seeded from luminance-sorted pixels. Snap every sprite pixel to its nearest palette colour.
5. **Outline.** Every transparent pixel next to (4-neighbour) a solid one becomes the darkest palette colour × 0.45.
6. The first toy the kid picks is the hero. Enemies use the other toy, mirrored horizontally.

## Tiles and items

* **Floor** comes from the bottom strip of the photo (82–100% of its height), snapped to a 5-colour background palette darkened to 80%.
* **Wall** comes from the top strip (2–30%), darkened to 55%, with brick mortar lines every 8 px.
* **Items and the exit door** are 12 × 12 templates scaled 2× and painted with the toys' own colours.

Exact pixels may differ between platforms because the masks differ. Sprites are therefore checked by eye against the golden photos, not byte for byte.
