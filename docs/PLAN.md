# Fletch: plan

**Outcome.** You install Fletch and a new cursor is on. One window shows every pack. Point at one and your pointer becomes
that cursor. Click, and the whole Mac has it. Close the window and Fletch is gone, but the cursor stays.

## What was checked (macOS 27.3, 26 Dec 2026)

- Swapping the pointer works for every app, proven on captured pixels over another app's window. It needs no
  Accessibility or Screen Recording permission.
- It uses private WindowServer calls (`CGSRegisterCursorWithImages`), so Fletch cannot be in the App Store and an
  update to macOS can break it. No public API does this.
- macOS 27 ignores the old arrow and text names. `ArrowS` and `IBeamS` must be set too.
- More than 24 frames is rejected with error 1000.
- Registering returns success even when macOS ignores it, so Fletch reads every cursor back.
- `CoreCursorUnregisterAll` brings back the numbered cursors. The arrow, text and wait cursors cannot be removed, so
  their originals are saved before the first change and put back.
- The visible pointer only changes on the next pointer movement.
- `CGSGetCursorScale` returns the pointer size from System Settings, and macOS applies it to pack cursors too.
  `CGSSetCursorScale` changes it live but does not save it. An ordinary app cannot save it: the write is refused.
- The cursors and the pointer size stay without Fletch. Read back on 28 Dec 2026 after more than a day without it, with the
  lid closed twice in between.
- macOS 27 answers to `IBeamXOR` too, with an 8 x 8 placeholder. `CoreCursorUnregisterAll` does not bring it back.

## What others found, not checked here

- MacBook Neo shows the system arrow instead of a small custom cursor. A clear canvas of 96 x 96 points stops it, an
  owner confirmed ([MaCursor #30](https://github.com/writronic/MaCursor/issues/30)). Fletch does this on that model only.
- With changed pointer colors in System Settings, macOS shows its own pointer outside the app
  ([MaCursor](https://github.com/writronic/MaCursor/blob/main/docs/troubleshooting.md),
  [Mousecape-swiftUI](https://github.com/sdmj76/Mousecape-swiftUI#faq)). Fletch then shows a line with a link.
- In dark code editors the text cursor falls back unless `IBeamXOR` is set.

## Building

- macOS 27 draws the current controls only for an app marked with a new SDK. SwiftPM marks 15.0, so `scripts/app.sh`
  corrects it.
- macOS 27's SDK needs Xcode for SwiftUI's `@State`. Fletch builds with the 26.5 SDK from the command line tools.

## Decisions

| Decision | Why | What would change it |
| --- | --- | --- |
| One window, one page, no settings | Everyone wants the same thing here: another cursor | More packs than one page can hold |
| Paws is the first pack and the one that is on after installing | It is plain to see that something changed, and the tail moves. Ink looked like the Mac's own arrow | |
| Closing the window quits. No menu bar icon | The cursor does not need the app | Something that has to run all the time |
| No plugins, since 0.2 | Trails and ripples need a running app. The code is in the tag `v0.1.0` | People asking for them |
| Choosing a pack adds Fletch to the login items, choosing macOS removes it | macOS drops cursors at logout. System Settings has the switch, so Fletch needs none | |
| At login Fletch looks again for 30 seconds, then quits | macOS may still be setting up its own pointer | A check that shows it is not needed |
| Installing is one Terminal line | Without a paid certificate, a browser download needs a trip to System Settings | A developer certificate |
| One click downloads and puts on | Get and then Use were two steps for one wish | |
| One size: the Mac's own pointer size | Two sizes that multiply each other are confusing | |
| A size chosen in Fletch gives way when System Settings changes | The last choice wins, wherever it was made | |
| Packs are SVG | Sharp at any pointer size, tiny files | |
| The gallery is a folder on GitHub | No server, changes are reviewed as pull requests | |

## Parts

| Part | Owns |
| --- | --- |
| `FletchCore/CursorServer` | The private cursor calls, saved originals, read-back |
| `FletchCore/SystemPointer` | Size from System Settings, and whether the pointer colors were changed |
| `FletchCore/Pack`, `Package` | The pack format and `.fletch` files |
| `FletchCore/Import*`, `PictureDraft` | `.cur`, `.ani`, `.inf`, `.cape`, pictures |
| `FletchCore/Gallery` | The online index and checksums |
| `Fletch/AppModel` | Everything the app remembers and does |

## Not in this version

Different cursors per app, switching with dark mode, Linux theme files, automatic app updates, signing with an Apple
developer certificate.
