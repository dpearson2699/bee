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

### Check the installed Bee with a real lid closure

Run this read-only check separately from `bee-verify launch`. It observes the running `/Applications/Bee.app` and leaves the app and settings alone.

1. Disconnect external displays. Start with an unlocked desktop, the lid open, and the panel lit.
2. Check that Bee is keeping the Mac awake with **Keep awake with the lid closed** on and **Keep the display on** off.
3. Run `.claude/skills/verify-bee/scripts/bee-verify-lid.swift` from the repo root. Wait for `READY`.
4. Close the lid for about five seconds. Reopen it and leave the brightness controls untouched until the check ends.

`PASS` requires the same Bee process to switch from `PreventUserIdleSystemSleep` to `PreventUserIdleDisplaySleep` and back. The backlight must reach zero within two seconds of the lid sensor reporting closed and stay dark for at least one second. The original brightness and system assertion must return within two seconds of reopening. The check samples the active, unlocked session and awake panel throughout.

A missing reading, an external display, or an incomplete cycle exits with an error. The default timeout is 90 seconds. Pass a duration in seconds as the only argument to change it.

Check an external display separately. With one connected, Bee should hold `PreventUserIdleSystemSleep` throughout.

## Gotchas

- While Bee is idle there is no assertion either way. Make it awake first or the switch has nothing to show.
- `Launch at login` on the same tab registers whichever Bee.app is running, here the `build/verify` copy. Don't toggle it in a verify run unless that feature is what you are checking, and switch it back.
