# Linux runbook: what the fixes for -39 still need, December 27, 2026

No new kernel. Everything runs on **`-38`, "Ubuntu on SSD"**, except the short part 3.
Why each item is needed: `docs/kernel-38-causes-2026-12-27.md`.

## 1. One command

In your checkout of this repository, in Linux:

    git pull
    sudo bash scripts/linux/glymur-ssd/collect-39.sh

It asks when it needs you, and goes on where it stopped when run again. `--status` shows what is
left, `--again STEP` repeats a step. Hands on: about 15 minutes. Hands off: about 30 minutes, and
one night.

| Step | What you do | What it is for |
| --- | --- | --- |
| `dump` | nothing | finds the memory dump of the stalled audio DSP and the log of that boot (`41b476ff`); the pushed log ends at 17 s, the stall was at 634 s |
| `power` | charger and USB out, programs closed, hands off for 6 minutes | the last figures were taken with the DSP dead |
| `votes` | nothing, 1 minute | what the CPU does when cores ask for different speeds, for the driver |
| `load` | save your work, nothing for 1 minute | whether the firmware limits itself at the highest speeds; stops at 90 °C or 65 W |
| `eyes` | look at the screen for 10 s | Night Light: does the picture turn yellow? |
| `sleep` | close the lid **for at least an hour, best overnight**, on battery, nothing on USB; open it and wait half a minute | power asleep, against Windows' 0.2 W; what Wi-Fi's firmware reports if it wakes the laptop |
| `connected` | on battery, plug in the hub with monitor, stick, card reader and receiver, **not the phone**; leave the lid **open**; after 10 minutes hold one key for half a second | a long sleep with everything connected; whether a CPU speed outlasts a sleep |
| `dsp` | no headset plugged in, work saved; nothing for up to 10 minutes | tries to make the DSP stop, with every message recorded |
| `pack` | plug the boot stick in | puts it all on the stick |

- **If `dsp` succeeds in stopping the DSP**, it takes a new memory dump and asks for a restart. Sound
  is gone until then. Restart, then run the same command once more for `pack`.
- `dsp` uses the headphone and microphone streams only. The speakers stay silent, so no pops.
- Sound is off during `sleep`, `connected` and `dsp`, and comes back after each.
- From the first run until the next restart, a recorder waits in the background for the DSP to
  stop. If that happens while you use the laptop, it saves the messages by itself: run
  `--again dsp` then, before you restart, to add the memory dump.
- If a sleep does not come back, hold the power button, start again and run the command again.

## 2. Do not

- Do not unbind sound drivers by hand after a stall: that reset the laptop.
- Do not commit the archive or the dumps. They hold HP's firmware. The stick is the way over.

## 3. Five questions on linux-next, 3 minutes

Only the device tree patch for upstream needs these; nothing else waits for them. Boot "Ubuntu on
SSD: linux-next, upstream device tree (test)" and run the same command. It asks about the
brightness keys, the touchscreen, the picture after the screen was dark, and the charger. If you
do it before `pack`, it goes into the same archive.

## 4. Back in Windows

Leave the stick plugged in. The archive is `glymur-logs/glymur-logs-….tar.xz` on it.
For the comparison, if not done yet, section 3 of `docs/linux-runbook-38-2026-12-27.md`; plug in
the same devices there as in `connected`, without the phone.
