# Linux runbook for kernel -32, December 22, 2026

**Superseded on 2026-12-23, never booted: use
`docs/linux-runbook-33-2026-12-23.md`.**

`-32` moves to Qualcomm's newest qcom-next (`04b1f42c4d2d`, Linux 7.4-rc7)
and adds one fix, for the speakers (`docs/upstream-check-2026-12-22.md`).
It is also the first qcom-next kernel with two changes made after `-31` was
built: the reworked EC driver, and device trees that name HP's firmware
under `qcom/glymur/hp/`. Package sha256 `e85380cc…` (`patches/README.md`); the
kit is staged and verified, and the stick's `grub.cfg` is unchanged.

| Change | For | Tested by |
| --- | --- | --- |
| `backports/0115`: the SoundWire driver waits for the link to stop before its clock is gated | bus clashes, the amplifiers dropping off | A0, A2 |
| `upstream/qcom-next/0005`: the EC driver's v3 (an event pending at probe or resume no longer blocks later ones; the backlight LED refuses writes) | hotkeys, mute LEDs, fan | A1a |
| firmware paths in lowercase `hp/`; the installer moved the files on 2026-12-17 and keeps `HP` as a link | battery, USB-C, audio (they need the ADSP) | A1 |
| base: Mahua's own GPU OPP table | GPU | A1 |
| base: USB3 PHY values, USB-C repeater reset | USB-A, devices attached at boot | A3 |
| base: USB power domains keep their state | suspend | B |

## A0. Baseline on `-31`, before installing

The fault is intermittent, so it needs a count before and after. On `-31`,
daily tree, right after a fresh boot and login, nothing playing:

    sudo bash check-speaker-cycle.sh

(from the stick's `glymur-tools/kernels/` directory). It opens the speakers 20 times, each after the
bus has suspended (4 to 5 minutes, silent, one quiet tone at the end). Leave
the laptop alone meanwhile. Keep the log. No bad try in 20 means the fault
did not show, and a clean `-32` run would then prove little: repeat with
`60`.

## Install

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

It installs `7.4.0-rc7-glymur-32` and copies the check scripts to your home
directory. Eject the stick's volume in Files, then reboot into **"Ubuntu on
SSD"**. "Ubuntu on SSD: previous kernel" boots `-31`.

**If the screen stays dark** or nothing responds after 2 minutes, hold the
power button, boot the previous kernel and save
`journalctl -b -1 -k > ~/k32-dark.txt`.

## A. Daily device tree

1. **The basics:** the battery's state, the clock, Wi-Fi, and

       journalctl -k -b | grep -iE "UBSAN|Oops|BUG:|WARNING" | head
       sudo cat /sys/kernel/debug/devices_deferred
       bash ~/check-mesa.sh

   **Pass:** `present` is 1, no such lines, glmark2 near `-31`'s 14958.
   If the battery is missing, check the firmware first:

       ls -l /usr/lib/firmware/updates/qcom/glymur/
       journalctl -k -b | grep -iE "remoteproc|firmware" | head -20

   **a. EC:** F9 and F6 toggle the mutes and their LEDs, F5 changes the
   keyboard backlight, the lid blanks the screen, and `sudo bash
   ~/check-ec.sh` lists the fan and four temperatures. Press F9 again after
   a few minutes: an event line stuck after the first event is what v3
   fixes.
2. **Speakers**, right after login, nothing playing:

       sudo bash ~/check-speaker-cycle.sh

   **Pass:** 0 bad tries, both amplifiers attached, the tone heard, and no
   `link failed to disconnect`. Compare with A0. Then use the laptop
   normally for a while, with a console switch and a few USB-C plugs, and
   run it again.
3. **USB:** reboot once with the receiver in a USB-C port; it should work
   at the login screen. Then `sudo bash ~/check-usb.sh`.
4. **External monitor**, once: `sudo bash ~/check-display.sh`.
5. **Display state**, for the record (which pipe, mixer and control path
   drive the panel; never saved so far), with no monitor attached:

       sudo sh -c 'cat /sys/kernel/debug/dri/*/state' > ~/k32-dri-state.txt

## B. Suspend (optional, can freeze the laptop)

`sudo bash ~/check-suspend.sh --console` from a text console, the charger
in at first, as on `-31`. The 10-minute cycle on battery is the one that
froze on `-21`, `-26` and `-31`.

## Hand back

- Both `speaker-cycle-*.txt` logs from `/var/log/glymur/`, and whether the
  tone was heard each time.
- Anything in A1, A3 or A4 that differs from `-31`.
- `~/k32-dark.txt` or photographs if it happened.
