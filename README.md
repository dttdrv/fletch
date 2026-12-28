<p align="center"><img src="design/icon.svg" width="128" alt="Fletch icon"></p>
<h1 align="center">Fletch</h1>
<p align="center">A Mac app for changing your cursor. Free and open source, for macOS 15 and later.</p>

<p align="center">
  <a href="https://github.com/dttdrv/fletch/releases/download/v0.3.0/fletch-launch.mp4"><picture><source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/film.avif"><img src="docs/film.jpg" width="838" alt="Clip from the Fletch video showing different cursors"></picture></a>
</p>

Fletch has 207 cursor packs, and you can make your own from any picture. The cursor works in every app and stays on after you quit Fletch or restart your Mac.

## Install

Download [Fletch.dmg](https://github.com/dttdrv/fletch/releases/latest/download/Fletch.dmg), open it and double-click Fletch. It copies itself to your Applications folder.

Fletch isn't notarized by Apple, so macOS will block it the first time. To allow it, go to System Settings > Privacy & Security, click Open Anyway, and open it again.

Or install it from Terminal, which skips that step. Run the same command to update.

```bash
curl -fsSL https://raw.githubusercontent.com/dttdrv/fletch/main/install.sh | sh
```

## How to use it

Hover over a cursor to try it and click it to use it. You can search by name or color, and 70 of the packs can be recolored.

To make a cursor from a picture, paste it or drop it on the window. A link to a picture works too. Fletch can also import Windows cursors (`.cur`, `.ani`, or a theme as a folder or ZIP) and Mousecape capes.

Click macOS in the list to get the normal cursor back. To uninstall Fletch, do that first, then delete the app and `~/Library/Application Support/Fletch`.

## Good to know

- macOS removes custom cursors when you log out. Fletch opens in the background when you log in, puts yours back and quits after about 30 seconds. You can turn this off in System Settings under Login Items.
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

Music in the [video](https://github.com/dttdrv/fletch/releases/download/v0.3.0/fletch-launch.mp4): "Office Plants" by 1000 Handz (1000Handz.com), CC BY 4.0, edited. https://creativecommons.org/licenses/by/4.0/
