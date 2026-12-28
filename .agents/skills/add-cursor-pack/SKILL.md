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
   Turn `pattern` fills into clipped shapes and filter shadows into the manifest's `shadow`. A clip path ignores even-odd holes,
   so paint over them. `resvg` shows the original without a browser.
5. If the arrow has one main color, put it in `color`. Without it the pack is missing when people type a color.
6. Draw all 23 cursors. The owner does not want packs that fall back to the Mac's own in places, or that show one picture everywhere.
   Themes for Linux have no `remove`: use their arrow with a cross where their copy badge sits, and say so in `LICENSE.txt`.
7. Run `scripts/gallery.sh`. To see the pack in the app before it is published, run
   `defaults write dev.fletch.app galleryURL "file://<this folder, with %20 for spaces>/gallery"`, and delete that key after.

## From pictures

Six pixels per point, PNG with 256 colors, 8 to 20 frames for an animation. That keeps a pack under 0.8 MB. A repository can
have one license for code and another for art, so look for an art or assets license next to `LICENSE`. A pack made this way:
`community/unicorn`.

## See it as the real pointer

```bash
.build/debug/fletch-tool apply packs/your-pack
.build/debug/fletch-tool restore
```

The pointer changes at its next movement, so a screenshot without moving it first shows the old one. Look at it on
white, on black, and at the largest size in System Settings. Open several frames of each animation, not only the first. Quit Fletch first, or it puts its own
pack back.

## Already looked at and left out

- License: Posy's cursors (non-commercial), xcursor-plan9, NEURODANCE, sainnhe's Capitaine fork, Chrome Glass Remastered (art not covered). Unclear: cat-cursors, KDE Classic remaster, zoramay pens, gradwaita, TinyHand, SamToki, Cursorority, naiwa, rohzzn.
- Copies Apple, Microsoft or another company: McMojave, WhiteSur, apple_cursor, retrosmart, AOSP, Amiga Workbench, MechtaFork, game and anime themes.
- Not complete: DMZ, Oxygen, Square (mxhagen), Phinger, ComixCursors, Haiku, X11 core.
- Too few pixels: Void Cursors, openzone, redglass, whiteglass.
- Too close to a pack we have: Vimix, Colloid, Numix, Material, Sweet, Dracula, Quintom, Polar, Afterglow, Mocu, chunky,
  mdernize, haku, Neonly, Borealis, Sunity, noir, maia, taiki, flatbed, thedot, the other Avela pointers.
