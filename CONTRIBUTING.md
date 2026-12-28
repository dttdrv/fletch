# Contributing

## Add a pack

1. Copy `packs/ink` to `community/your-pack` and replace the images. A pack needs all 23 cursors to be added to the gallery.
   The fields are described in [docs/PACKS.md](docs/PACKS.md).
2. If you're converting someone else's theme, its license must allow modified copies. Put a link to it in `source` and the full
   license in `LICENSE.txt`. Please don't submit characters, logos or brands you don't have the rights to.
3. Check it and try it on your own pointer:

   ```bash
   scripts/build.sh
   .build/debug/fletch-tool check community/your-pack
   .build/debug/fletch-tool apply community/your-pack
   .build/debug/fletch-tool restore
   ```

4. Run `scripts/gallery.sh`.
5. Open a pull request with a screenshot.

Merged packs show up in the app without a new release.

## Change the app

Please open an issue first so we can discuss it. Notes on macOS and past decisions are in [docs/PLAN.md](docs/PLAN.md).
