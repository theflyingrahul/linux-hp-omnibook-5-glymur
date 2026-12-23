# Linux runbook for kernel -33, December 23, 2026

`-33` replaces `-32`, which was built and staged but never booted: it has
everything `-32` had, on final Linux 7.4 (qcom-next `36a13cf6e949`, tag
`qcom-next-7.4-20261222`), and four more fixes
(`docs/upstream-check-2026-12-23.md`). Package sha256 `afaae8e1…`
(`patches/README.md`). The kit is staged and verified, and the stick's
`grub.cfg` is unchanged. A read-only `chkdsk` afterwards found one lost 32 KB
fragment on the stick; every kit file matches its hash, so it does not affect
the install.

| Change | For | Tested by |
| --- | --- | --- |
| `backports/0116`: the panel's link is read before its colour depth is chosen | the panel starting at 6 bits per colour | A0, A1 |
| `backports/0117`: three of Mahua's GPU thermal zones slow the GPU at 95 °C | GPU heat, now that the clock is not capped | A7 |
| `backports/0118`: playback buffers are queued only while the DSP graph runs | the audio DSP hanging after a pause | A8 |
| `backports/0119`: the speaker driver's register map in runtime suspend | a crash when the driver is unbound | nothing to run |
| `backports/0115` (from `-32`): the SoundWire driver waits for the link to stop before its clock is gated | bus clashes, the amplifiers dropping off | A0, A3 |
| `upstream/qcom-next/0005` (from `-32`): the EC driver's v3 (an event pending at probe or resume no longer blocks later ones; the backlight LED refuses writes) | hotkeys, mute LEDs, fan | A2a |
| firmware paths in lowercase `hp/` (from `-32`); the installer moved the files on 2026-12-17 and keeps `HP` as a link | battery, USB-C, audio (they need the ADSP) | A2 |
| base (from `-32`): Mahua's own GPU OPP table | GPU | A2 |
| base (from `-32`): USB3 PHY values, USB-C repeater reset | USB-A, devices attached at boot | A4 |
| base (from `-32`): USB power domains keep their state | suspend | B |

## A0. Baseline on `-31`, before installing

Boot "Ubuntu on SSD" (still `-31`), the daily tree, and log in. Do the two
steps in this order: the speaker check takes long enough for the screen to
blank, which spoils the panel reading.

1. **Panel colour**, before the screen has blanked once:

       sudo sh -c 'cat /sys/kernel/debug/dri/*/eDP-1/dp_debug' | grep -E "bpp|rate|lanes"

   `bpp = 18` is the fault. It goes away once the screen has been turned off
   and on, so a later reading of 24 proves nothing; reboot and read again. If a
   fresh boot still reads 24, the login itself may have switched the display
   off and on: note it and go on.
2. **Speakers**, nothing playing. From the stick's `glymur-tools/kernels/`
   directory:

       sudo bash check-speaker-cycle.sh

   It opens the speakers 20 times, each after the bus has suspended (4 to 5
   minutes, silent, one quiet tone at the end). Leave the laptop alone
   meanwhile and keep the log. The fault is intermittent: no bad try in 20
   means it did not show, and a clean `-33` run would then prove little, so
   repeat with `60`.

## Install

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

It installs `7.4.0-glymur-33` and copies the check scripts to your home
directory. Eject the stick's volume in Files, then reboot into **"Ubuntu on
SSD"**. "Ubuntu on SSD: previous kernel" boots `-31`.

**If the screen stays dark** or nothing responds after 2 minutes, hold the
power button, boot the previous kernel and save
`journalctl -b -1 -k > ~/k33-dark.txt`.

## A. Daily device tree

1. **Panel colour**, right after a boot, before the screen has blanked:

       sudo sh -c 'cat /sys/kernel/debug/dri/*/eDP-1/dp_debug' | grep -E "bpp|rate|lanes"

   **Pass:** `bpp = 24` (or 30), and the picture is as steady as on `-31`.
   Then let the screen blank and wake it once.
2. **The basics:** the battery's state, the clock, Wi-Fi, and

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
3. **Speakers**, right after login, nothing playing:

       sudo bash ~/check-speaker-cycle.sh

   **Pass:** 0 bad tries, both amplifiers attached, the tone heard, and no
   `link failed to disconnect`. Compare with A0. Then use the laptop
   normally for a while, with a console switch and a few USB-C plugs, and
   run it again.
4. **USB:** reboot once with the receiver in a USB-C port; it should work
   at the login screen. Then `sudo bash ~/check-usb.sh`.
5. **External monitor**, once: `sudo bash ~/check-display.sh`.
6. **Display state**, for the record (which pipe, mixer and control path
   drive the panel; never saved so far), with no monitor attached:

       sudo sh -c 'cat /sys/kernel/debug/dri/*/state' > ~/k33-dri-state.txt
7. **GPU thermal zones:**

       grep -l gpuss /sys/class/thermal/thermal_zone*/type | while read f; do d=$(dirname $f); echo "$(cat $f) $(cat $d/trip_point_*_type | tr '\n' ' ') $(ls -d $d/cdev[0-9]* 2>/dev/null | grep -vc _)"; done

   **Pass:** all five `gpuss` zones list a `passive` trip and at least one
   cooling device.
8. **Audio after a pause:** play something for 10 minutes or more, pause it
   for a minute, play again, then switch to another track. Then

       journalctl -k -b | grep -E "Error queuing playback|CMD timeout"

   **Pass:** the sound comes back and no such lines.

## B. Suspend (optional, can freeze the laptop)

`sudo bash ~/check-suspend.sh --console` from a text console, the charger
in at first, as on `-31`. The 10-minute cycle on battery is the one that
froze on `-21`, `-26` and `-31`.

## Hand back

- Both `speaker-cycle-*.txt` logs from `/var/log/glymur/`, and whether the
  tone was heard each time.
- Anything in A2, A4 or A5 that differs from `-31`.
- The `bpp` line from `-31` (A0) and from `-33` (A1), and the output of A7.
- `~/k33-dark.txt` or photographs if it happened.
