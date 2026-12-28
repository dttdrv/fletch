<h1 align="center">Fletch</h1>
<p align="center">New cursors for your Mac. Point at one to try it. Click to keep it.</p>

<p align="center">
  <a href="https://github.com/dttdrv/fletch/releases/download/v0.3.0/fletch-launch.mp4"><picture><source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/film.avif"><img src="docs/film.jpg" width="838" alt="A black Mac arrow turns into jelly, a paper plane, pixels, a cat, neon, a watermelon and a banana. Someone types pizza and it is a slice of pizza. Then more than 200 cursors around the words 200+ cursors."></picture></a>
</p>

<p align="center">
  <a href="https://github.com/dttdrv/fletch/releases/download/v0.3.0/fletch-launch.mp4"><b>Watch the film with sound</b></a> (32 seconds)<br>
  <sub>Music: "Office Plants" by 1000 Handz (1000Handz.com), CC BY 4.0, edited. https://creativecommons.org/licenses/by/4.0/</sub>
</p>

<p align="center">
  <a href="https://github.com/dttdrv/fletch/releases/latest/download/Fletch.zip"><b>Download for Mac</b></a><br>
  Free and open source. macOS 15 or newer.
</p>

- **The whole Mac changes**, in every app. No permissions to grant.
- **Nothing keeps running.** Close the window and Fletch is gone. The cursor stays, also after a restart.
- **More than 200 packs in one window.** One click and it is on your pointer. Many come in any color.
- **Every pack is complete.** Links, text, dragging, resizing, waiting: all 23 cursors match.
- **One field finds it.** Type “pizza”, “spooky” or “pink”. Pink shows every pack that can be pink.
- **Paste a picture or a link** and it is your cursor. Fletch removes the background.
- **Bring your own.** Drop Windows cursors (`.cur`, `.ani`, a theme folder or its ZIP) or a Mousecape `.cape`.

## Install

**With Terminal.** Paste this. Fletch opens and a new cursor is on. Run the same line to update.

```bash
curl -fsSL https://raw.githubusercontent.com/dttdrv/fletch/main/install.sh | sh
```

You can [read the script](install.sh) first.

**Without Terminal.** Fletch is not signed with a paid Apple certificate, so macOS stops it once:

1. [Download Fletch](https://github.com/dttdrv/fletch/releases/latest/download/Fletch.zip) and open it. macOS says it cannot check the app. Close that message.
2. Go to System Settings, Privacy & Security, and click Open Anyway.

Fletch puts itself in your Applications folder.

## Go back

Click **macOS**, the first one in the list. To remove Fletch, do that, then move the app and
`~/Library/Application Support/Fletch` to the Trash.

## Good to know

- **Restarts.** macOS drops custom cursors when you log out. Fletch opens for half a minute at login, without a window, puts
  yours back and quits. To stop that, turn Fletch off in System Settings, Login Items.
- **Pointer colors.** If you changed the pointer colors in System Settings, macOS can show its own pointer instead. Click
  Reset Colors there.
- **macOS updates.** Apple has no public way to change the system pointer, so Fletch uses a private one, and an update can
  break it. If macOS refuses a cursor, Fletch puts the originals back and tells you.
- **Internet.** Fletch reads its list of packs from this repository and downloads the ones you try. A link you paste is opened too. It sends nothing else.
- **Own pointers.** Some apps and games draw their own. Fletch cannot change those.
- After you go back to macOS, the spinning wait cursor has 24 steps instead of 30 until you log out.

## Add a pack

Packs are SVG files and a short JSON file. See [CONTRIBUTING.md](CONTRIBUTING.md). To ask for one, [open an
issue](https://github.com/dttdrv/fletch/issues/new/choose).

## Build it

You need Apple's command line tools (`xcode-select --install`), not Xcode.

```bash
scripts/app.sh debug && open dist/Fletch.app
```

## License

The app is [MIT](LICENSE). The packs in `packs/` are CC0. Every pack in `community/` keeps the license of its artist, in its
own folder.
