# Fletch

Mac app that replaces the system pointer. Swift 6, SwiftUI inside an AppKit shell, no dependencies, builds without Xcode.

- `Sources/CursorSPI`: headers for private WindowServer calls. Every new private call goes here.
- `Sources/FletchCore`: packs, plugins, gallery, cursors. No UI.
- `Sources/Fletch`: the app. `Sources/fletch-tool`: checks packs and builds the gallery.
- `packs/`, `plugins/`: ship inside the app. `community/`: only in the gallery. `gallery/`: generated, except `FEATURED`.
- Formats: `docs/PACKS.md`, `docs/PLUGINS.md`. Facts and decisions: `docs/PLAN.md`. Past mistakes: `MISTAKES.md`.
- Workflows: `.agents/skills/add-cursor-pack`, `.agents/skills/check-plugin`, `.agents/skills/publish-release`.
- Progress and next steps, on this Mac only: `lanes/*/STATE.md`.

## Commands

```bash
scripts/build.sh          # build, prints only errors and warnings
scripts/app.sh debug      # dist/Fletch.app for this Mac
scripts/app.sh            # release for Apple silicon and Intel, plus Fletch.zip
scripts/gallery.sh        # check everything and rebuild gallery/
```

## Boundaries

- Swift only. Plugins are data, never code.
- No code or art from Mousecape (non-commercial license) or MaCursor (GPL).
- A pack in `community/` needs a license that allows changed copies, its source link and `LICENSE.txt`.
- Trying a build changes the real pointer on this Mac. `fletch-tool restore` brings the originals back.
