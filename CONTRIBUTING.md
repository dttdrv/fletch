# Contributing

## Add a pack

1. Copy `packs/ink` to `community/your-pack` and draw over it. Only the arrow is required. [docs/PACKS.md](docs/PACKS.md)
   explains every field.
2. Converting someone else's theme? Its license must allow changed copies. Add the link in `source` and the full license in
   `LICENSE.txt`. No characters, logos or brand names that belong to someone else.
3. Check it and try it on your own pointer:

   ```bash
   scripts/build.sh
   .build/debug/fletch-tool check community/your-pack
   .build/debug/fletch-tool apply community/your-pack
   .build/debug/fletch-tool restore
   ```

4. Run `scripts/gallery.sh`.
5. Open a pull request with a picture of it.

Once it is merged, it shows up in everyone's Fletch. No new release is needed.

## Change the app

Open an issue first. Fletch stays small on purpose: one window, almost no settings, nothing in the background. Facts about macOS
and past decisions are in [docs/PLAN.md](docs/PLAN.md).
