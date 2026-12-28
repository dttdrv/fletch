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
- A list of 250 packs is 3.9 MB, and URLSession does not cache one that large. Fletch keeps its version (`gallery.json.etag`)
  and downloads the list only when it changed. GitHub answers 304 to that.
- Loading 250 installed packs takes about 0.1 to 0.2 seconds, because images are checked once, when a pack is added.
- Apple's English word embedding does not know “halloween” or “christmas”. Little words (“going”, “like”) are close to
  everything, so only the nouns of a pack's name and summary count, up to a distance of 1.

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
| One window, one page. The gear only has the pointer size | Everyone wants the same thing here: another cursor | More packs than one page can hold |
| One field finds and makes cursors: words, colors, pictures, links | Searching, importing and creating were three places for one wish | |
| Something added is on the pointer at once, and Edit comes after | A form before the result was the slow part | |
| A pack in the gallery has every cursor. `fletch-tool check` and the gallery build refuse others | A pointer that falls back to the Mac's own looks broken | |
| No cursors from emoji, since 0.3 | One picture for everything is not a cursor pack. Pictures stay, they are the person's own | |
| Packs are found by their words, then by meaning, with Apple's word embedding on the Mac | “dessert” finds Chocolate, without a connection or a word list of our own | |
| Something added gets its id from its content | Two files called “cursors” are two packs, and the same picture twice is one | |
| A newer version of a pack arrives while the older one is already on | A click must not wait for a server | |
| Quitting waits for a download, at most 10 seconds | A click right before closing still counts, a dead server does not keep Fletch open | |
| A light or dark edge that would vanish next to the chosen color takes the opposite side | White on white and black on black cannot be seen | |
| Shades move in OKLCH and keep their place between black and white | In HSB, yellow turned muddy and black became a blob | |
| `color` names the main body of the arrow, never an accent. A pack where most cursors do not change has no `color` | “Pink” has to be pink | |
| Drawing goes through Apple's Image Playground sheet | macOS 27 deprecates drawing without it (`ImageCreator`) | |
| The pack in use has a card with all its cursors and its colors | The owner calls it part of the identity of Fletch. Never remove or shrink it | A list that fills the window |
| The disk image is a normal drag to Applications window | It is what people know | Double-click to install. That still works for people who open Fletch inside the image |
| A color belongs to a pack on this Mac, it is not a new pack | One pack stays one tile | |
| Paws is the first pack and the one that is on after installing | It is plain to see that something changed, and the tail moves. Ink looked like the Mac's own arrow | |
| Closing the window quits. No menu bar icon | The cursor does not need the app | Something that has to run all the time |
| No plugins, since 0.2 | Trails and ripples need a running app. The code is in the tag `v0.1.0` | People asking for them |
| Choosing a pack adds Fletch to the login items, choosing macOS removes it. A chosen size counts too | macOS drops cursors and the size at logout. Nobody wants to lose them, so there is no switch. If it is off in System Settings, Fletch says so | |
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
| `FletchCore/Arrival` | Files, folders, ZIP files and links, turned into packs |
| `FletchCore/Meaning`, `Recolor` | Words that are close to each other, packs in another color |
| `FletchCore/Gallery` | The online index and checksums |
| `Fletch/AppModel` | Everything the app remembers and does |

## Not in this version

Different cursors per app, switching with dark mode, Linux theme files, automatic app updates, signing with an Apple
developer certificate.
