---
name: check-plugin
description: Prove that a Fletch plugin or a change to effect drawing works on the real pointer. Use after adding or changing a plugin, EffectLayers, PluginHost, PluginPad or PointerTracker, or when an effect is misplaced, late or invisible. Not for cursor packs.
---

# Check a plugin on the real pointer

A picture of the effect alone proves nothing: it once had the right shape at the mirrored height. Prove where it is.

1. Format: `docs/PLUGINS.md`. Run `.build/debug/fletch-tool check` on the plugin folder, then `scripts/gallery.sh`.
2. Build with `scripts/app.sh` and use that release app. Note `activePack` and `enabledPlugins` from
   `defaults read dev.fletch.app` first, and wait until nobody is using the Mac.
3. **Position.** Switch the plugin on by its own switch. Rest the pointer near the top, the middle and the bottom of the
   screen, capture the whole screen each time, and capture again with the pointer in a corner. Compare the two within 100
   points of the pointer and take the median of the changed pixels, for x and for y. An average is pulled away by
   anything else that changes on the screen. Spotlight changes everything else instead.
4. **Click effects** are over in half a second. Start the capture first and click up to 20 ms later, or it shows nothing.
5. **Tracking.** Move the pointer in an oval, record with ScreenCaptureKit, and compare each frame's `displayTime` with
   the path, in x and in y. An ordinary screenshot shows the pointer and the effect from different moments, so do not
   judge the lead from one. Expected values: `docs/PLAN.md`.
6. **Card.** Look at the card in light and dark mode: the effect stands out and the summary is not cut off.
7. Switch the plugin off, put the noted settings back, and remove what the check downloaded to
   `~/Library/Application Support/Fletch`.
