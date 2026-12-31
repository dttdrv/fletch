# Mistakes

- **Restore lost the user's arrow.** `CoreCursorUnregisterAll` does not bring back the arrow, text and wait cursors.
  Prevented by saving their originals before the first change (`CursorServer.saveOriginals`).
- **The pointer size read as 0.** `CGSGetCursorScale` takes a `float`, not a `CGFloat`. The types in `CursorSPI.h` were
  checked against real values. Check a new private call the same way.
- **`@State` did not compile.** The macOS 27 SDK needs Xcode's macros. `scripts/env.sh` picks the 26.5 SDK.
- **A test replaced the cursor the owner had just picked.** Test runs share the app's settings with the copy in use. Read
  `defaults read dev.fletch.app activePack` before a test, change nothing else, and put it back after.
- **The app had old-style controls on macOS 27.** SwiftPM writes the lowest supported system as the SDK. Prevented in
  `scripts/app.sh`.
- **A test of the first launch hung for minutes.** The copy had a download mark set by hand, so macOS stopped it and asked
  the person at the Mac. That path stayed blocked, even for a clean copy. Test the move to Applications with an unmarked
  copy in a new folder whose path contains `/AppTranslocation/`.
- **The app advertised a setting that breaks it.** The README told people to use the pointer colors in System Settings.
  Three other cursor apps say that macOS then shows its own pointer. Read what the others tell their users to turn off
  before promoting a system setting. Fletch now says so itself, in `SystemPointer.hasChosenColors`.
- **One new kind of item would have hidden the whole gallery** from older versions. `Gallery` now skips what it cannot
  read.
- **Fletch would have hung after every login.** It called `terminate` from a main actor task, and `applicationShouldTerminate`
  waits for another one, which could not start. Quitting from the window worked. Test the login path with a launch event that
  carries `keyAELaunchedAsLogInItem` and wait until the process is gone.
- **The pointer flicked through the whole pack after each click.** The `instantly` flag of `CGSRegisterCursorWithImages` puts
  that cursor on the pointer while Fletch is in front. Every check read the result afterwards, so only a recording showed it.
  Now only the arrow has the flag. After a change to `apply`, record the pointer with `screencapture -v -C` and look at the
  frames.
- **Automated clicks for the demo landed in another app.** A game came to the front halfway through the recording, and an
  earlier take showed a private window after Fletch closed. Before every click, check that Fletch is in front and stop if it is
  not. Record on a display nobody uses, and delete a take that shows anything else.
- **`sfltool dumpbtm` asked for a password and hung, twice.** The login item can be read from the log instead, see the
  `publish-release` skill.
- **`open` started an old copy of the app.** The old one was moved to another folder as `Fletch.app`, and macOS opened that one
  although the path pointed to Applications. Keep an old copy as a ZIP, and check the running file with `lsof -p <pid>`.
- **A test copy changed the real pointer.** The script that takes the pointer calls out of the copy failed, and the build went on with
  the real code. Such a script must stop the build when it fails, and the copy must be searched for `CursorServer.apply`,
  `CursorServer.restore` and `SystemPointer.size =` before it runs.
- **A ZIP could write far more than it stated.** The size came from the archive's own list, and a wrong list unpacked 400 MB.
  `ulimit -f` does not stop it on macOS either. `Arrival.unpack` counts what really comes out before it writes anything.
- **The first letter typed from the cursors got lost.** A text field selects everything when it gets the focus, so “pizza”
  became “izza”. `FinderBar` puts the caret at the end. A SwiftUI `selection` binding did not do it reliably.
- **Colors were judged from a few packs, and most of the others were wrong.** White cursors vanished in white edges, black ones
  became blobs, and in some packs only an accent changed. After a change to `Recolor` or a pack's `color`, render the arrow, link,
  text, grab and wait cursors of every pack with `color` in all nine swatches, on dark and on white, and look at all of them.
- **A cursor that starts small took 10 GB.** The window enlarges a cursor by its drawn part, and the first frame was a dot. `ArtCache`
  now looks at all frames and never enlarges the canvas more than four times past its place. Try sizes from the smallest drawing
  in the largest canvas.
- **A vector file ended the app.** macOS follows `<use>` in circles until the stack is full. `VectorUses` looks first. Anything new
  that reads an SVG from outside must ask it too. It compares names loosely: the first version copied macOS's rules one by one, and a
  space, `USE`, `xml:id` or a second link still got through.
- **Closing or quitting looked like a hang.** `terminate` inside `windowWillClose` kept the closed window on the screen until the
  last download ended, and macOS ignores Quit while a sheet is open. Test both with a download that never answers.
- **A Swift regex stalled the color picker.** It took forty times as long as a loop over the bytes, for every cursor and every step.
  Measure a drag on Paws, the heaviest pack, after a change to `Recolor` or `ArtCache`.
- **The owner took a test copy for the app.** It had the same name, and it crashed. A test copy needs its own name and window title,
  opens no system panels, and the installed app is quit normally before it is replaced.
- **Fletch vanished while someone used it.** `/Applications/Fletch.app` was replaced under the open copy, and macOS ended that one half a
  minute later without a report. `install.sh` ends Fletch, waits until it is gone and only then replaces it. Do the same by hand.
- **The published disk image had no background.** Its look was never seen in Finder, only the file link was checked. The cause was the
  `pBBk` entry, see the publish-release skill. Look at a thing people will look at before it is published.
- **The card with all cursors was removed, and the owner wanted it.** “The square takes too much space, remove it” was in a message about
  cursors, and there was a pack called Square. Before removing a large part of the window, check what else the words can mean.
- **The copy on the disk image stayed open after installing.** It called `terminate` from a main actor task, the same trap as after
  a login. Quit through `NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0)`, everywhere.
- **Right after a push, the app got the old gallery.** GitHub keeps the gzip copy of a file for 5 minutes, and only that one was
  old. Ask with `curl --compressed`, and install for the final check after that time.
- **Tests opened many windows on the owner's screen.** A test copy belongs under the desktop window, one at a time, without a Dock
  icon. `window.level` below `CGWindowLevelForKey(.desktopWindow)` still draws and can be recorded.
- **After a gallery update, packs no longer loaded and old ones hid the new.** The window still had the old list, and a downloaded copy
  always won. A click that fails now fetches the list again, and `isOutdated` lets the new version win. After a change to the gallery
  code, run it on data from before the update, with a gallery that changes while the window is open.
- **31 Dec 2026. A local update looked complete but the card was missing.** The 01:41 disk image and Applications
  executable matched each other. Both differed from the 01:50 build with the full card. All said 0.3.1.
  Compare the executable to the intended artifact, then inspect the card and the app path before calling an update installed.
- **31 Dec 2026. Scrolling was costly even with cached art.** A moving blur on each tile cost 520 ms of process CPU
  per three-page pass versus 320 ms with fixed edge strips in matched background builds. Check the same category
  boundary in both directions. Search timings cannot establish scrolling performance.
- **31 Dec 2026. A quick scroll changed position twice.** The lazy stack around lazy grids revised the offset
  by about 195 points on a section change. Stable rows removed the second move. Compare wheel steps as well as
  page animations. A scrolling FPS count must exclude idle redraws of the animated cursors.
