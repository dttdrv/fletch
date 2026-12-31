---
name: publish-release
description: Publish a new version of Fletch on GitHub. Use when a change should reach people who install it.
---

# Publish a release

The owner approves each release first. People get the newest release through `install.sh`, so a broken one reaches everyone.

1. Raise `VERSION`. Run `scripts/gallery.sh` if a pack changed, then `scripts/app.sh`.
2. Commit, push, then `gh release create v<version> dist/Fletch.zip dist/Fletch.dmg --title "Fletch <version>" --notes-file <file>`.
   A release has these two files and nothing else, no video.
   Keep the file names. `install.sh` asks for `Fletch.zip`, the README links to `Fletch.dmg`. Write the notes and the README in
   ordinary sentences that say what changed, without slogans.
3. Save the settings with `defaults export dev.fletch.app <file>`. Run `defaults delete dev.fletch.app galleryURL` if it is set:
   it makes Fletch read a gallery on this Mac, so the check would miss a broken published one. Quit Fletch normally with native Computer Use and confirm it exited. Closing with rules keeps it running.
4. Run the install line from `README.md`. For the first launch, delete the settings and the app before it. For an update,
   leave Fletch open.
5. Check: the cursor is on, Fletch is under Login Items after a first launch, a pack from the gallery works, and closing
   the window without rules ends the process while the cursor stays. For app rules, use two distinct installed packs, switch
   between a ruled and unruled app, check the cursor registrations in both directions, remove the temporary rule and verify normal close.
   The installed executable should match the unpacked release. Check the path and the full cursor card on screen even if
   the version number matches. `sfltool dumpbtm` asks the person at the Mac for a password, so read
   the login item from the log: `log show --last 1m --predicate 'process == "backgroundtaskmanagementd"' | grep fletch`.
6. Put the settings back with `defaults import`, and the login item as it was.

## The disk image

`scripts/app.sh` makes `Fletch.dmg`. The look of its window is in `scripts/disk`: `background.tiff` (600 x 400 points, at 1x and 2x)
and `DS_Store`, made once with [dmgbuild](https://github.com/dmgbuild/dmgbuild). To change the size, icon places or volume name, make
a new image with dmgbuild and copy the `.DS_Store` out of it. It must have no `pBBk` entry, or Finder shows no background since macOS
26.2. dmgbuild 1.6.7 leaves it out, older ones do not.

Look at the window in Finder before publishing. Use another volume name for that, because Finder takes the background from any open
disk with the same name. The path and status bars cover the lowest 56 points for people who turned them on.

To test installing without touching `/Applications`, build a copy with another bundle identifier and target folder, put it on a
disk image and open it from there. Check that the first copy quits, the new one opens, the disk is ejected, and that both also
happen when an older copy is open.

## Pictures and the film

- `docs/film.avif` is the moving picture on top of the README, cut from the film: 1280 wide, 60 frames per second, 12 seconds. The
  same as a GIF is many times larger. `docs/film.jpg` shows instead for people who turned motion off, and in browsers without AVIF.
- The film itself is not in the repository, the README or a release. The owner posts it, with the music credit.
- The picture for shared links is uploaded by hand: Settings, General, Social preview. 1280 x 640, under 1 MB.
