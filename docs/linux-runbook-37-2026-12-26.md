# Linux runbook for kernel -37, December 26, 2026

One run for two purposes: to see whether `-37`'s changes work, and to collect what
the next kernel needs. `-38` waits for these logs. The kit is on the stick since
December 27.

Same base as `-36` (qcom-next `8f886faff6c7`, still the newest). Reasons for each
change: `docs/kernel-37-review-2026-12-26.md`.

| Change | Where | What to see |
| --- | --- | --- |
| A dead audio DSP no longer freezes the desktop | all trees | only if it happens: no sound, the rest goes on |
| Speakers after a sleep with an open stream | all trees | the `rounds` step: a tone at the end |
| Wi-Fi: a failed start in resume costs about 1.5 s, not 6.5 s | all trees | the `rounds` and `sleep` steps |
| Lid: both edges stay armed in sleep, proven on `-36` | now all trees | the `sleep` step |
| A headset no longer refuses sleep | test tree | the `headset` step |
| Video encoder: the right buffer without an option | test tree | the `video` step |

**The volume stays capped**, and hardware video stays off in the daily tree.

## 1. Install

In Linux, from `glymur-tools/kernels/` on the stick, as your normal user:

    bash install-from-usb.sh

"Ubuntu on SSD: previous kernel" then boots `-36`.

## 2. Test

Restart into **"Ubuntu on SSD"**, on battery, and run this before the laptop has
slept. It is the same command on every boot: it knows the tree, does what is left
there and says what to boot next.

    sudo bash ~/test-37.sh

| Boot | Step | What you do |
| --- | --- | --- |
| **Ubuntu on SSD** | `clock` | nothing, 15 s; only on a boot that has not slept |
| | `touchpad` | nothing, 5 s; leave the touchpad alone |
| | `rounds` | nothing for 3 minutes, the screen goes dark 30 times; then listen for one short tone |
| | `sleep` | three sleeps, ended with a key on the keyboard; the lid closed for 2 minutes, then for 10 |
| | `ec` | press F5, F9 and F11 when asked |
| **Ubuntu on SSD: test device tree** | `headset` | plug a headset in and pull it out, twice; the step records what the codec does |
| | `video` | nothing |
| **Ubuntu on SSD: pin test** | `pins` | save everything first; use the laptop for a few minutes |

- `--status` shows what is left, `--again STEP` repeats one step.
- If `sleep` passes, suspend stays enabled.

## 3. Collect the logs

With the boot stick plugged in, also if you stop early:

    sudo bash ~/collect-logs.sh

It puts one archive into `glymur-logs/` on the stick: the test logs and kernel
journals of the `-36` and `-37` boots, and `.work/k36-…` if it is there. Without the
stick it goes to your home folder. **Keep it private;** do not push it.

## 4. Please note down

- **Cursor:** does it still jump while you type? Roughly when, and on which tree?
- **Keyboard and sleep on the charger:** on `-36` it woke the laptop in one of three
  sleeps there, and in all of them on battery. Try a few sleeps on the charger and
  note whether a key or only the touchpad ended them. This needs suspend enabled,
  so do it after `sleep` has passed.
- **If the sound goes away:** does the desktop go on?

## Palms on the touchpad

Three things keep a palm from moving the cursor or tapping:

| What | State |
| --- | --- |
| The touchpad says "this is a palm"; the kernel passes it on and libinput drops the touch | in place, but under macOS this touchpad was seen to say it late or not at all |
| libinput treats touches that start near the left, right or upper edge with suspicion (8 mm at the sides, 4 mm at the top) | on for every built-in touchpad of this size |
| Touches that start while you type are ignored | **needs a rule here:** libinput 1.31.3 does not know that an I²C keyboard is built in. `install-from-usb.sh` adds it to `/etc/libinput/local-overrides.quirks`; it applies from the next login |

The rule was checked against libinput's source and its own checker, but not yet on
the laptop. The `touchpad` step proves it: libinput must report that it has paired
the touchpad with the keyboard.

If that passes and the cursor still jumps, two causes are left: a palm that already
lies on the touchpad before the first key, which this rule does not cover, or the
"Touch jump detected and discarded" that libinput logged on `-17` and `-21`. libinput
cannot judge by size or pressure, because this touchpad reports neither.

## If something goes wrong

- **No sound any more, and the log says "DSP does not answer":** the new behaviour.
  Save your work and restart, then run the command again; it records it.
- **It freezes all the same:** hold the power button, start the same tree, run the
  same command. It records the freeze.
- **The speakers are silent:** answer `n` in `rounds`, and collect the logs before you
  restart.
- **The pin test does not start, or restarts by itself:** hold the power button and
  boot "Ubuntu on SSD". Nothing else is affected.
- **`-37` is worse in daily use:** boot "Ubuntu on SSD: previous kernel".

**Do not run `check-hwkey.sh`:** it hangs the laptop. The new copy refuses to start;
one from an earlier kit in your home folder does not.

## After this: `-38`

Planned, all in one build:

- **One device tree.** What the test tree adds moves into the main one. The test and
  pin-test trees and their menu entries go; the minimal tree stays as the fallback.
- **From these logs:** why pulling out a headset is not seen and its codec stops
  answering, what stops the audio DSP, whether the CPU follows Linux on a fresh boot,
  and why the keyboard does not always wake the laptop.
- **Already known:** a memory polling interval of 1 s instead of 2 ms, which saved 0.5
  to 1.5 W on `-31`, and the posted fixes for `ffmpeg`'s hardware decoding.
