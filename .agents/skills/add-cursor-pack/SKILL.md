---
name: add-cursor-pack
description: Draw a new cursor pack for Fletch or convert an existing cursor theme, then put it in the gallery. Use for new packs, theme conversions, wrong click points and license questions about packs.
---

# Add a cursor pack

1. Read `docs/PACKS.md`. `packs/ink` is a good example.
2. For someone else's theme, read the license in its own repository. It must allow changed copies. Leave out
   non-commercial and no-derivatives licenses, art that copies Apple or Microsoft, and names that are someone's
   trademark. Put the source link and commit in the first line of `LICENSE.txt`.
3. Take click points from the theme's build config, scale them with the drawing, and look at them on the image. Theme
   configs are sometimes wrong.
4. macOS skips SVG filters, masks, `<use>` and CSS without an error. Compare each cursor with the original in a browser,
   because `check` cannot see a missing part.
5. Run `scripts/gallery.sh`.

## See it as the real pointer

```bash
.build/debug/fletch-tool apply packs/your-pack
.build/debug/fletch-tool restore
```

The pointer changes at its next movement, so a screenshot without moving it first shows the old one. Look at it on
white, on black, and at the largest size in System Settings. Quit Fletch first, or it puts its own
pack back.

## Already looked at and left out

- License: Posy's cursors (non-commercial), xcursor-plan9, NEURODANCE, sainnhe's Capitaine fork. Unclear: cat-cursors, KDE Classic remaster.
- Copies Apple, Microsoft or another company: McMojave, WhiteSur, apple_cursor, retrosmart, AOSP, game and anime themes.
- Too few pixels: openzone, redglass, whiteglass.
- Too close to a pack we have: Vimix, Colloid, Numix, Material, Sweet, Dracula, Quintom, Polar, Afterglow.
