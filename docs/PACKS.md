# Cursor packs

A pack is a folder in `community/` (or in `packs/`, for the ones inside the app) with a `pack.json` and its images.

```json
{
  "format": 1,
  "id": "ink",
  "name": "Ink",
  "author": "Fletch",
  "license": "CC0-1.0",
  "summary": "One short, plain sentence.",
  "category": "minimal",
  "backdrop": { "light": "#F2B632", "dark": "#8A6410" },
  "shadow": { "y": 1, "blur": 2, "opacity": 0.35 },
  "cursors": {
    "arrow": { "image": "arrow.svg", "size": [32, 32], "hotspot": [5, 4] },
    "wait":  { "frames": ["wait-01.svg", "wait-02.svg"], "frameDuration": 0.05, "size": [28, 28], "hotspot": [14, 14] }
  }
}
```

| Field | Meaning |
| --- | --- |
| `id` | Lowercase letters, digits and dashes. Same as the folder name. |
| `license`, `source` | An SPDX license name, and the page of the original artwork if you converted someone else's. Put the full license in `LICENSE.txt`. |
| `category` | `minimal`, `classic` or `playful`. |
| `backdrop` | The color behind the pack in the app, for light and dark appearance. |
| `color` | Optional. The color of the main body in the SVG files, like `#101114`, not of an accent. People can then pick another. Lighter and darker shades of it change too, and an edge that would vanish next to the new color turns dark or white. Leave it out if most cursors in the pack do not have this color. |
| `shadow` | Optional. Drawn by the app under every cursor, in points. Leave room for it in the canvas. |
| `size` | Canvas size in points, up to 128 x 128. The macOS arrow is about 12 x 18 points of ink on a 28 x 40 canvas. |
| `hotspot` | The point that clicks, in points from the top left. |
| `image` / `frames` | One image, or 2 to 24 frames. macOS rejects more than 24. An animated arrow stands still when Reduce Motion is on. |
| `frameDuration` | Seconds per frame. |

## Images

SVG is best, because it stays sharp at every pointer size. PNG works too: give it at least 4 pixels per point.

macOS draws the SVG itself. Use paths, basic shapes, transforms, solid fills, linear and radial gradients, strokes,
opacity and clip paths. Do not use filters, masks, CSS classes, `<style>`, `<text>`, `<use>`, external files or scripts.
Set `width`, `height` and `viewBox` to the canvas size.

## Cursors

A pack in the gallery has all 23. In a pack for yourself only `arrow` is required, and anything you leave out keeps the macOS version.

| Name | When you see it |
| --- | --- |
| `arrow` | Almost always |
| `text`, `vertical-text` | Over text |
| `link` | Over links |
| `grab`, `grabbing` | Over something you can drag, and while dragging it |
| `busy` | An app is working, you can still click (usually animated) |
| `wait` | An app is stuck (usually animated) |
| `crosshair` | Picking a point or an area |
| `copy`, `alias`, `not-allowed`, `remove` | While dragging files: copy, make a shortcut, cannot drop, will vanish |
| `context-menu`, `help` | A menu or help is available |
| `resize-x`, `resize-y`, `resize-nwse`, `resize-nesw`, `move` | Resizing left-right, up-down, both diagonals, and moving |
| `cell` | Over spreadsheet cells |
| `zoom-in`, `zoom-out` | Zooming |

## Check it

```bash
scripts/build.sh
.build/debug/fletch-tool check community/your-pack
.build/debug/fletch-tool apply community/your-pack
.build/debug/fletch-tool restore
```
