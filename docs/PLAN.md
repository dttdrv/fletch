# Fletch: plan

**Outcome.** You install Fletch and a new cursor is on. Point at a picture, and your pointer becomes that cursor. You click, and the whole Mac
has it. Plugins work the same way: point to try, switch on to keep.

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
- AppKit resets `isGeometryFlipped` on a layer that belongs to a view. Only a view with `isFlipped` measures from the top.
- Fast pointer, about 1700 points a second in an oval: effects are 2 to 3 points off to the side and 2 up or down, 1.7 ms
  behind (median, 480 to 507 frames, Mac on power). Without the extra frame of look-ahead it is 10 ms.
- macOS 27 draws the current controls only for an app marked with a new SDK. SwiftPM marks 15.0, so `scripts/app.sh`
  corrects it.
- macOS 27's SDK needs Xcode for SwiftUI's `@State`. Fletch builds with the 26.5 SDK from the command line tools.

## Decisions

| Decision | Why | What would change it |
| --- | --- | --- |
| Three pages in the toolbar, no settings window | Open at Login is in the menu bar, the rest needs no choice | A fourth page |
| The first launch puts Ink on and turns on Open at Login | Nothing is left to set up | People who do not want a login item |
| Installing is one Terminal line | Without a paid certificate, a browser download needs a trip to System Settings | A developer certificate |
| A plugin runs inside its own card while you point at it | You see what it does before it is on, and the page stays still | |
| One button, Use, downloads and puts on | Get and then Use were two steps for one wish | |
| Click effects move on a steep curve but fade evenly | On one curve they were gone in a tenth of a second | |
| One size: the Mac's own pointer size | Two sizes that multiply each other are confusing | |
| A size chosen in Fletch gives way when System Settings changes | The last choice wins, wherever it was made | |
| Two-color packs take the pointer colors from System Settings if they were changed | One place for colors, no control in Fletch | |
| Packs are SVG | Sharp at any pointer size, tiny files | |
| Plugins are JSON that Swift draws | They follow the pointer frame by frame, and cannot do harm | An effect that cannot be described |
| Effects read the pointer each display frame and look ahead | Mouse events arrive late, so shapes drawn from them trail | |
| The gallery is a folder on GitHub | No server, changes are reviewed as pull requests | |

## Parts

| Part | Owns |
| --- | --- |
| `FletchCore/CursorServer` | The private cursor calls, saved originals, read-back |
| `FletchCore/SystemPointer` | Size and colors from System Settings |
| `FletchCore/Pack`, `Package` | The pack format and `.fletch` files |
| `FletchCore/Import*`, `PictureDraft` | `.cur`, `.ani`, `.inf`, `.cape`, pictures |
| `FletchCore/PluginHost`, `PointerTracker`, `EffectLayers` | Plugins, timing, drawing |
| `FletchCore/PluginPad` | A plugin inside its card |
| `FletchCore/Gallery` | The online index and checksums |
| `Fletch/AppModel` | Everything the app remembers and does |

## Not in this version

Different cursors per app, switching with dark mode, Linux theme files, automatic app updates, signing with an Apple
developer certificate.
