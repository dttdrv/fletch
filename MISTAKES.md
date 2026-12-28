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
