# The receiver in the USB-A port on -39, December 28, 2026

**The LDO7_B test could not be run:** the mouse failed before the rail was switched off, and fails with the normal
device tree too. LDO7_B stays always on; whether the port needs it is still open. Logs:
`captures/2026-12-27-k39/usb-a-*.txt`. Test: `docs/linux-runbook-usb-a-rail-2026-12-27.md`.

## What was seen

A Dell receiver (full speed), plugged in directly, both USB-C ports otherwise empty:

| Boot | Port | Result |
| --- | --- | --- |
| `-39`, test tree (LDO7_B not always on) | USB-A | found, then `-71`; mouse sends nothing. `FAIL` in step 1, rail with 2 users |
| `-39`, normal tree (always on) | USB-A | the same, on each plug (`-71`, `-75`, `-32`) |
| `-39`, normal tree, same boot | first and second USB-C | found at the first try, no error |
| `-39`, then again | USB-A | `-71` |

**On earlier kernels it was never shown to be reliable:** `-23` ran for about a minute and then kept resetting;
linux-next failed, though its tree keeps LDO7_B on. `-38` worked, but that was **one plug of 5 s**: "all three times" in
`docs/runbook-results-38-2026-12-27.md` was one plug in each of the three ports.

## Why

**The USB-A port's eUSB2 repeater is not described, in any device tree from `-3` to `-39`** (all those installed were
read). Only the USB-C ports have theirs, and there full speed works. Linux cannot reset or set up a repeater it does
not know, so the port depends on what the firmware left. That is the likely root cause, not proven.

High speed and SuperSpeed are not affected in the same way: the boot stick runs at 5 Gb/s.

Ruled out:

- **LDO7_B:** on for the whole boot in the normal tree.
- **The eight rails that `-39` no longer keeps on:** all are on, the PHY's two included (LDO4_C, LDO4_F_E1).
- **The port's own nodes:** the same in `-38` and `-39`, apart from phandle numbers.
- **The order of plugging:** USB-C first and USB-A last, as on `-38`, changes nothing.

Where the repeater is not (`docs/usb-a-repeater-2026-11-21.md`, `docs/runbook-results-26-2026-11-22.md`): no SMB2370
at SPMI SID 11, no PTN3222 on `i2c5` at 0x40 to 0x4f.

## Next

1. **Was `-38` lucky?** "Previous kernel", the receiver five times into USB-A for 10 s each. If all five
   work, something in `-39` broke it; if not, the port was always unreliable.
2. **Find the repeater:** how HP's UEFI sets up this port, in the BIOS file.
3. The LDO7_B test again, once a mouse works there.

Until then: receivers and mice work in the USB-C ports and behind a hub.
