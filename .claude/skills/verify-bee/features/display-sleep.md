# Display sleep

By default Bee only keeps the Mac awake and lets the display turn off. A Settings switch keeps the display on too while Bee is awake.

## Sub-features

- `display-on` switching it on changes the assertion to display sleep prevention.
- `display-off` switching it off with the lid open goes back to system sleep prevention.
- `lid-backlight` closing the lid with no external display turns off the backlight and keeps the desktop active while Bee holds **Keep awake with the lid closed** and **Keep the display on** is off.

## How to get to it (user POV)

- Settings → General → `Keep the display on`.

## Driving it with bee-verify

Preconditions:

- Bee is awake for any reason (T3 thread, schedule, or `bee-verify menu "Keep Awake" "1 Hour"`).

- **Open.** Run `bee-verify settings General`. The dump shows `AXCheckBox | Keep the display on | 0`.
- **On.** Run `bee-verify toggle "Keep the display on"` (`= 1`), then `bee-verify state`. The assertion line for our pid reads `PreventUserIdleDisplaySleep`, and the snapshot has `"preventsDisplaySleep": true`.
- **Off.** Run the toggle again (`= 0`). The assertion reads `PreventUserIdleSystemSleep` and the snapshot has `false`.

## Physical lid check

With **Keep awake with the lid closed** on, **Keep the display on** off, and no external display, record the current brightness. Close the lid and check from another device that Bee holds `PreventUserIdleDisplaySleep`, the backlight reaches zero, and the desktop still responds. Open the lid and check that the original brightness and `PreventUserIdleSystemSleep` return. With an external display connected, the assertion should stay at `PreventUserIdleSystemSleep` throughout.

## Gotchas

- While Bee is idle there is no assertion either way. Make it awake first or the switch has nothing to show.
- `Launch at login` on the same tab registers whichever Bee.app is running, here the `build/verify` copy. Don't toggle it in a verify run unless that feature is what you are checking, and switch it back.
