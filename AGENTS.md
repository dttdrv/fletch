# Fletch

Mac app that replaces the system pointer. Swift 6, SwiftUI inside an AppKit shell, no dependencies, builds without Xcode.

- `Sources/CursorSPI`: headers for private WindowServer calls. Every new private call goes here.
- `Sources/FletchCore`: packs, gallery, cursors. No UI.
- `Sources/Fletch`: the app. `Sources/fletch-tool`: checks packs and builds the gallery.
- `packs/`: ship inside the app. `community/`: only in the gallery. `gallery/`: generated, except `FEATURED`.
- Pack format: `docs/PACKS.md`. Facts and decisions: `docs/PLAN.md`. Past mistakes: `MISTAKES.md`.
- Workflows: `.agents/skills/add-cursor-pack`, `.agents/skills/publish-release`.
- Progress and next steps, on this Mac only: `lanes/*/STATE.md`.

## Commands

```bash
scripts/build.sh          # build, prints only errors and warnings
scripts/app.sh debug      # dist/Fletch.app for this Mac
scripts/app.sh            # release for Apple silicon and Intel, plus Fletch.zip
scripts/gallery.sh        # check everything and rebuild gallery/
```

## Boundaries

- Swift only. Packs are data, never code.
- Nothing runs after the window closes: no menu bar icon, no helper. Cursors stay on without the app.
- No code or art from Mousecape (non-commercial license) or MaCursor (GPL).
- A pack in `community/` needs a license that allows changed copies, its source link and `LICENSE.txt`.
- Trying a build changes the real pointer on this Mac. `fletch-tool restore` brings the originals back.
