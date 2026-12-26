# Mistakes

- **Restore lost the user's arrow.** `CoreCursorUnregisterAll` does not bring back the arrow, text and wait cursors.
  Prevented by saving their originals before the first change (`CursorServer.saveOriginals`).
- **Effects trailed the pointer.** They were drawn from mouse events through JavaScript. Prevented by reading the
  pointer once per display frame in `PointerTracker`. Do not draw from mouse events.
- **The pointer size read as 0.** `CGSGetCursorScale` takes a `float`, not a `CGFloat`. The types in `CursorSPI.h` were
  checked against real values. Check a new private call the same way.
- **`@State` did not compile.** The macOS 27 SDK needs Xcode's macros. `scripts/env.sh` picks the 26.5 SDK.
- **A test replaced the cursor the owner had just picked.** Test runs share the app's settings with the copy in use. Read
  `defaults read dev.fletch.app activePack` before a test, change nothing else, and put it back after.
- **Plugins were drawn at the mirrored height.** AppKit had reset the layer's flip. The check looked at the shape of the
  effect, never at where it was, and the tracking test only compared x. Prevented by `Surface.View`, which is flipped
  itself. Check an effect at the top and at the bottom of the real screen, in the release app, and measure x and y.
- **The app had old-style controls on macOS 27.** SwiftPM writes the lowest supported system as the SDK. Prevented in
  `scripts/app.sh`.
- **A test of the first launch hung for minutes.** The copy had a download mark set by hand, so macOS stopped it and asked
  the person at the Mac. That path stayed blocked, even for a clean copy. Test the move to Applications with an unmarked
  copy in a new folder whose path contains `/AppTranslocation/`.
