---
name: add-cursor-pack
description: Draw a new cursor pack for Fletch or convert an existing cursor theme, then put it in the gallery. Use for new packs, theme conversions, wrong click points and license questions about packs. Not for plugins.
---

# Add a cursor pack

1. Read `docs/PACKS.md`. `packs/ink` is a good example.
2. For someone else's theme, read the license in its own repository. It must allow changed copies. Leave out
   non-commercial and no-derivatives licenses, art that copies Apple or Microsoft, and names that are someone's
   trademark. Put the source link and commit in the first line of `LICENSE.txt`.
3. Take click points from the theme's build config, scale them with the drawing, and look at them on the image. Theme
   configs are sometimes wrong.
4. If the pack has exactly two colors, declare `colors`. Then every fill and stroke must be one of those two strings.
5. macOS skips SVG filters, masks, `<use>` and CSS without an error. Compare each cursor with the original in a browser,
   because `check` cannot see a missing part.
6. Run `scripts/gallery.sh`.

## See it as the real pointer

```bash
.build/debug/fletch-tool apply packs/your-pack
.build/debug/fletch-tool restore
```

The pointer changes at its next movement, so a screenshot without moving it first shows the old one. Look at it on
white, on black, and at the largest size in System Settings. If Fletch is running, it puts its own pack back at the next
app switch: quit it first.
