# Linux runbook for kernel -36, December 25, 2026

**December 26: skip `hwkey`, it froze the laptop.** Results:
`docs/runbook-results-36-2026-12-26.md`.

`-36` replaces `-35`, which was built but never booted: it has everything from
there and the following. Same base (qcom-next `8f886faff6c7`, still the newest).

| Change | Where | What to see |
| --- | --- | --- |
| Wi-Fi after sleep: goes on without a missing message, logs why a start failed | all trees | the `suspend` step |
| EC driver: one useless register write gone, two comments right | all trees | F9, F5 and the LEDs as before |
| Lid: both edges stay armed in sleep | test tree | a sleep with the lid open lasts |
| Speakers: the amplifiers' voltage and current feedback runs | test tree | the `speakers` step |
| Headset: the stuck interrupt bit is cleared, "unplugged" is known | test tree | the `jack` step |
| Video encoder: a larger working buffer | test tree, by the test only | the `video` step |
| Reserved pins: 15 instead of 224 | **a tree of its own** | it starts, or not |

**The volume stays capped.** The feedback is only the first step: the DSP does
not protect the speakers yet. Do not raise the limit
(`docs/speaker-protection-2026-11-10.md`).

## Install

The kit and the new menu entry "Ubuntu on SSD: pin test" are on the stick since
December 25. In Linux, from the stick's `glymur-tools/kernels/`, as your normal
user:

    bash install-from-usb.sh

"Ubuntu on SSD: previous kernel" then boots `-34`.

If you installed before the evening of December 25, run it again: the test
scripts were corrected, and it now also makes the touchpad ignore your palms
while you type, from the next login on. The kernel is not installed twice. The
check for the touchpad is in `docs/camera-shutter-presence-2026-12-15.md`.

## Test

The same command on every boot. It knows the tree, does what is left there and
says what to boot next:

    sudo bash ~/test-36.sh --keep-ram

What `--keep-ram` gives up is in `docs/linux-runbook-35-2026-12-25.md`; leave it
out to keep the protection.

1. **"Ubuntu on SSD"**: `panel` (goes dark three times), `monitor` (plug in the
   hub, unplug it), `ramlog` (restarts once).
2. **"Ubuntu on SSD: test device tree"**: `speakers` (listen for one short
   tone), `jack` (plug a headset in and out three times), `suspend` (press a key
   in each of three sleeps, then close the lid for 2 minutes), `video`, and last
   `hwkey`, which reads one register and could hang.
3. **"Ubuntu on SSD: pin test"**: only this one. Save everything first.

## If something goes wrong

- **The pin test does not start, or restarts by itself:** hold the power button
  and boot "Ubuntu on SSD". Nothing else is affected. Then HP protects a pin that
  the other laptops do not, and the last lines on the screen help to find it; a
  photo is enough.
- **No sound on the test tree:** boot "Ubuntu on SSD"; its sound path has no
  feedback. The step's log says whether the amplifiers dropped off the bus.
- **A frozen sleep:** hold the power button, start the same tree, run the same
  command. It records the freeze.
- **The screen stays dark after a blank:** Ctrl+Alt+F3, then Ctrl+Alt+F2.

Suspend stays masked unless `sudo bash ~/check-suspend.sh --drain` passes too.
