<p align="center"><img src="design/icon.svg" width="128" alt="Fletch icon"></p>
<h1 align="center">Fletch</h1>
<p align="center">A Mac app for changing your cursor. Free and open source, for macOS 15 and later.</p>

<p align="center">
  <picture><source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/film.avif"><img src="docs/film.jpg" width="838" alt="Different cursors made with Fletch"></picture>
</p>

Pick a cursor for your Mac or use a different one in each app. Fletch comes with 14 packs, including Axolotl and Enamel. The gallery has 209 in all.

## Install

Download [Fletch.dmg](https://github.com/dttdrv/fletch/releases/latest/download/Fletch.dmg), drag Fletch to Applications and open it.

Fletch isn't notarized by Apple, so macOS may block it the first time. To allow it, go to System Settings > Privacy & Security, click Open Anyway, and open it again.

Or install it from Terminal, which skips that step. Run the same command to update.

```bash
curl -fsSL https://raw.githubusercontent.com/dttdrv/fletch/main/install.sh | sh
```

## Pick a cursor

Hover over a pack to try its arrow. Click to use the whole set. The card at the top shows the other cursors in the pack. Hover over any of them to try it.

- Search by name or color. Type `pink` to see which packs you can turn pink. You can recolor 72 packs.
- Use the arrows next to Settings to sort by category or name, or put installed packs first. Fletch remembers your choice.
- To make a cursor, drop a picture on the window or paste a picture or its link. You can also import Windows cursors (`.cur`, `.ani`, a theme folder or ZIP) and Mousecape capes.

## Use a different cursor in one app

1. Open **Settings** in Fletch and click **Add App**.
2. Pick a running app or choose **Other…** to find one on your Mac.
3. Choose an installed pack next to the app’s name. Choose **macOS** to use the standard pointer in that app.

If a pack is missing from the menu, click it in the gallery to install it, then reselect your usual pack. Click the minus next to an app to remove its rule.

Closing the window quits Fletch unless you have app rules. With rules, Fletch keeps switching cursors in the background without a menu bar icon. Press ⌘Q in Fletch to use your usual cursor everywhere until you reopen it.

## Go back to the Mac pointer

Select **macOS** in the gallery and remove any app rules. To uninstall, also click **Use System Size** if available, quit Fletch and delete the app and `~/Library/Application Support/Fletch`.

## Good to know

- macOS removes custom cursors when you log out. Fletch opens in the background when you log in, puts yours back and quits after about 30 seconds unless you have app rules. You can turn this off in System Settings under Login Items.
- If you changed the pointer color in System Settings, macOS may show its own pointer instead. Reset Colors in the same place fixes that.
- Apple has no public API for changing the system cursor, so Fletch uses a private one. A macOS update could break it.
- Some apps and games draw their own cursor, and Fletch can't change those.
- Fletch goes online to get packs from this repository and to open links you paste. It doesn't collect any data.

## Build from source

You need Apple's command line tools (`xcode-select --install`).

```bash
scripts/app.sh debug && open dist/Fletch.app
```

To add a pack, see [CONTRIBUTING.md](CONTRIBUTING.md). To request one, [open an issue](https://github.com/dttdrv/fletch/issues/new/choose).

## License

The app is [MIT](LICENSE) and the packs in `packs/` are CC0. Packs in `community/` keep their original licenses, which are included in each folder.
