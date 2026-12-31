---
name: check-gallery-scrolling
description: Compare Fletch gallery scrolling, hover or edge rendering when the selected pack, window visibility or input can change the result.
---

# Compare gallery scrolling

Use the real gallery on both sides. Keep the active pack, color, size, installed packs, window dimensions and column count
equal. Check the full card. Protect the current pointer and do not select a pack to measure scrolling. Use one copy at a time.
For a release check, also follow the installed binary checks in the publish-release skill.

Use native Computer Use only. If focus must stay elsewhere, do not launch the ordinary window. App.showWindow calls
NSApp.activate(). For a background comparison, use separately named optimized copies with the same nonactivating
window setup, below the desktop, as described in MISTAKES.md. Confirm the only window changes on both sides.
Never mix an ordinary window on one side with a below-desktop window on the other.

In the scroll area's accessibility tree, check for Scroll Down and Scroll Up. Start at the top and move one page.
Alternate three steps down and three steps up, checking position and category after each pass. With seven columns and
the original gallery, the lower viewport included Playful and Minimal and the return reached Playful. Compare actual rows
on both builds. A new search should jump to the beginning. Check a color and clear it. Inspect the card and soft edges.

Record per-process CPU time from idle to idle, separately for each direction. Keep the cold pass visible. Compare
multiple runs on each side. To isolate an effect, hold the rest of the gallery code fixed. Accessibility action duration
includes client overhead. Only claim visible smoothness from frame measurements with the window visible.

## Visible frames

For FPS, use a visible nonactivating window on a confirmed separate display. Check its refresh rate. Use the same
size and starting row on each build. Compare six native Scroll Down actions, then six Scroll Up actions.
Include the first descent. A single wheel event can jump a whole page with no intervening animation.
Use it separately to check for a second offset change after the event.

Compare scroll geometry with the window server's display timestamps for just this window. Strobe's timing
probe counts every redraw, including idle cursor animations. A SwiftUI offset change alone cannot show whether
the frame appeared. For a movement count compare the plain parts of two tile columns, outside the fixed card,
edge effects, artwork and search field. Count only changed frames during motion and exclude waits at rest.
Check the movement signal stays flat at rest. Keep measurement code out of the shipped app.
