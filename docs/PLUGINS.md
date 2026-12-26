# Plugins

A plugin draws around the pointer. It is a folder in `community/` with one file, `plugin.json`. There is no code to
write: you describe the shapes, and Fletch draws them in time with your display. A plugin cannot see the screen, files
or keyboard.

```json
{
  "format": 1,
  "id": "ripple",
  "name": "Ripple",
  "author": "Fletch",
  "license": "MIT",
  "summary": "A ring where you click.",
  "symbol": "circle.circle",
  "backdrop": { "light": "#FFD9E1", "dark": "#CF9CA8" },
  "settings": [
    { "key": "color", "label": "Color", "type": "color", "default": "#2F7DF6" },
    { "key": "size", "label": "Size", "type": "number", "default": 56, "min": 24, "max": 200 }
  ],
  "click": [
    { "shape": "ring", "color": "$color", "size": "$size", "width": 5,
      "from": { "scale": 0.15 }, "to": { "scale": 1, "opacity": 0, "width": 1 }, "duration": 0.5 }
  ]
}
```

Use at least one of `follow` and `click`. `backdrop` is the color of the card that shows the plugin, in light and dark
mode. Pick one your effect stands out on. `symbol` is an [SF Symbols](https://developer.apple.com/sf-symbols/) name for
the menu bar. Keep `summary` under 32 characters, or the card cuts it off.

## Values

- A number is a number, `"$key"` for a setting, or `[low, high]` for a random value each time.
- A color is `"#RRGGBB"`, `"$key"` for a setting, or a list to pick from.

## `follow`: shapes that stay on the pointer

| Field | Meaning |
| --- | --- |
| `shape` | `circle`, `ring`, `spotlight` (dims everything else) or `trail` |
| `color`, `opacity` | How it looks |
| `size` | Across, in points |
| `width` | Line width of a ring or trail |
| `length` | Seconds a trail stays |
| `pressed` | `scale` and `opacity` while the button is down |

## `click`: shapes drawn once per click

| Field | Meaning |
| --- | --- |
| `shape` | `circle`, `ring` or `square` |
| `button` | `left` or `right`. Leave it out for both |
| `count` | How many pieces |
| `color`, `size`, `width` | How each piece looks |
| `spread` | How far the pieces fly from the pointer |
| `fall`, `spin` | How far they drop, and how many degrees they turn |
| `from`, `to` | `scale`, `opacity` and `width` at the start and the end |
| `duration`, `delay` | Seconds |

## Check it

```bash
scripts/build.sh
.build/debug/fletch-tool check community/your-plugin
```
