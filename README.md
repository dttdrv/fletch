# Fletch

New cursors for your Mac. Point at one to try it. Click to keep it.

![Fletch, with the cursors page open](docs/cursors.png)

- **The whole Mac changes**, in every app. No permissions to grant.
- **Discover** has more packs and plugins, all with an open license. One click and it is on your pointer.
- **One size.** The slider is your Mac's own pointer size, the same one as in System Settings.
- **Your colors.** If you changed the pointer colors in System Settings, the two-color packs use them.
- **Any picture** can be a cursor. Drop it on the window. Fletch removes the background.
- **Plugins** add a trail, a ripple, a halo for screen recordings, a spotlight or confetti. Point at a card to try it.
- **Bring your own.** Drop Windows cursors (`.cur`, `.ani`, a theme folder) or a Mousecape `.cape`.

![The Plugins page](docs/plugins.png)

![The Discover page](docs/discover.png)

## Install

Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/dttdrv/fletch/main/install.sh | sh
```

That is all. Fletch opens, a new cursor is on, and it comes back after every restart. Run the same line to update.
Needs macOS 15 or newer. You can [read the script](install.sh) first.

<details>
<summary>Without Terminal</summary>

1. Download `Fletch.zip` from [Releases](../../releases/latest) and open it.
2. Open Fletch. macOS says it cannot check the app, because Fletch is not signed with a paid Apple certificate.
3. Go to System Settings, Privacy & Security, and click Open Anyway. You do this once.

Fletch puts itself in your Applications folder.
</details>

To build it yourself you need Apple's command line tools (`xcode-select --install`):

```bash
scripts/app.sh debug && open dist/Fletch.app
```

## Go back

Click **macOS** in the list. To remove Fletch, click macOS, quit Fletch from the menu bar, and move the app and
`~/Library/Application Support/Fletch` to the Trash.

## Good to know

- Apple has no public way to change the system pointer, so Fletch uses a private one. A macOS update can break it. If
  macOS refuses a cursor, Fletch puts the originals back and tells you.
- macOS drops custom cursors at logout, so Fletch opens at login. Turn that off in its menu bar menu.
- macOS also puts the pointer back to the size in System Settings at login. Fletch sets yours again when it opens.
- After a restore, the spinning wait cursor has 24 steps instead of 30 until you log out.
- Some apps and games draw their own pointer. Fletch cannot change those.

## Add a pack or a plugin

Packs are SVG files and a short JSON file. Plugins are one JSON file, no code. See [Packs](docs/PACKS.md) and
[Plugins](docs/PLUGINS.md), then open a pull request that adds a folder to `community/` or `plugins/`.

## License

The app is [MIT](LICENSE). The packs in `packs/` are CC0. The plugins are MIT. Every pack in
`community/` keeps the license of its artist, in its own folder.
