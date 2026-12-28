---
name: publish-release
description: Publish a new version of Fletch on GitHub. Use when a change should reach people who install it.
---

# Publish a release

The owner approves each release first. People get the newest release through `install.sh`, so a broken one reaches everyone.

1. Raise `VERSION`. Run `scripts/gallery.sh` if a pack changed, then `scripts/app.sh`.
2. Commit, push, then `gh release create v<version> dist/Fletch.zip --title "Fletch <version>" --notes-file <file>`.
   The file must be called `Fletch.zip`, the installer asks for that name.
3. Save the settings with `defaults export dev.fletch.app <file>`. End the running Fletch by its process ID.
4. Run the install line from `README.md`. For the first launch, delete the settings and the app before it. For an update,
   leave Fletch open.
5. Check: the cursor is on, Fletch is under Login Items after a first launch, a pack from the gallery works, and closing
   the window ends the process while the cursor stays. `sfltool dumpbtm` asks the person at the Mac for a password, so read
   the login item from the log: `log show --last 1m --predicate 'process == "backgroundtaskmanagementd"' | grep fletch`.
6. Put the settings back with `defaults import`, and the login item as it was.

If the window looks different, replace `docs/fletch.png` and `docs/demo.gif`. For the GIF, put a plain page of your own right
behind Fletch: closing it brings the next app to the front, and that may show something private.
