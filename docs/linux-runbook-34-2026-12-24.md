# Linux runbook for kernel -34, December 24, 2026

`-34` is `-33` on qcom-next's newest snapshot (`8f886faff6c7`, tag
`qcom-next-7.4-20261224.1`, still final Linux 7.4) with eleven more patches,
nine of them for suspend and Wi-Fi (`docs/upstream-check-2026-12-24.md`), and small
fixes to the EC driver before its v3 is sent upstream. One is a switch for a
hardware video experiment (part C). Package sha256 `3f365c77…`
(`patches/README.md`).

What it should change: on `-33` the Wi-Fi firmware once did not start on
resume. The screen stayed dark for about 114 s and Wi-Fi was gone until a
reboot (`docs/runbook-results-33-2026-12-24.md`). On `-34`:

- the dark wait is at most about 10 s;
- if the firmware still does not start, the driver tries again in the
  background and at every later resume;
- the log says what state the chip was in.

The failure came once in five suspends, so a few good cycles do not prove it
gone. The recovery itself has never run on hardware.

Until this is tested, keep suspend masked on `-33`:

    sudo systemctl mask sleep.target suspend.target

## Install

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

It installs `7.4.0-glymur-34` and copies the check scripts to your home
directory. Eject the stick's volume in Files, then reboot into **"Ubuntu on
SSD"**. "Ubuntu on SSD: previous kernel" boots `-33`.

**If the screen stays dark** or nothing responds after 2 minutes, hold the
power button, boot the previous kernel and save
`journalctl -b -1 -k > ~/k34-dark.txt`. The panel's PHY patch was moved to
reworked code for this kernel, so this is the first thing to watch.

## A. Daily device tree

1. **Panel:** right after login

       sudo sh -c 'cat /sys/kernel/debug/dri/*/eDP-1/dp_debug' | grep -E "bpp|rate|lanes"

   **Pass:** `bpp = 24`, 2 lanes, as on `-33`; the picture is steady, and it
   comes back after a blank and wake.
2. **The basics:** Wi-Fi connects, which also confirms that a reboot brings it
   back after `-33`'s failure; the battery's state; then

       journalctl -k -b | grep -iE "UBSAN|Oops|BUG:|WARNING" | head
       sudo cat /sys/kernel/debug/devices_deferred

3. **Speakers:** `sudo bash ~/check-speaker-cycle.sh`. **Pass:** 0 bad tries,
   as on `-33`.
4. **EC:** `sudo bash ~/check-ec.sh`. This is the exact driver to be sent
   upstream. **Pass:** as on `-33`. F9 still gives `KEY_MICMUTE`, F11 still
   arrives from the keyboard (LCtrl+F17), and

       journalctl -k -b | grep -E "unknown EC event|cannot (read|clear) EC"

   prints nothing. If it names event `0x1e`, note which key you pressed.
5. **Charge limit:** nothing to run. If GNOME's battery-health setting now
   reports an error, note it: the driver used to hide them.

## B. Suspend

Save your work first. Unplug the external monitor and use the laptop alone,
so that its display errors do not mix with Wi-Fi's.

1. The charger in, from a text console (Ctrl+Alt+F3):

       sudo bash ~/check-suspend.sh --console

   Each cycle now lists the Wi-Fi firmware's start. **Pass:** nothing listed,
   the screen back within a few seconds, Wi-Fi reconnected, in all four.
2. **If the screen stays dark after waking, wait 30 s** before touching the
   power button. Then see whether Wi-Fi returns by itself within a minute. If
   `wlo1` stays off, turn Wi-Fi off and on once in GNOME's menu. If networks
   are listed but joining one times out, note it: `backports/0129` is meant to
   prevent that.
3. Answer `n` to keeping suspend enabled unless every cycle passed. If they
   passed, answer `y`, use the laptop normally for a day with the lid, and
   then run

       journalctl -k -b | grep -E "no mission mode|failed to start mhi|recovered from the failed resume"

   Lines here mean that it failed and how it ended. Send them all: `no mission
   mode` carries the chip's state.
4. **The boot stick:** after the last cycle, `lsblk` and
   `journalctl -k -b | grep -E "error -71|setup address|Device offlined"`.
   If it has dropped off, unplug it, wait 10 s, plug it in again and note
   whether it comes back. On `-33` it dropped off after the fourth resume.
5. **The EC after a suspend** (not recorded on `-33`): press F9 twice and F5
   three times. The microphone mute and its LED follow, and GNOME shows the
   backlight level each time.
6. **The 10-minute cycle on battery** comes last: it froze the laptop on
   `-21`, `-26` and `-31`, and was skipped on `-33`. The script offers it at
   the end.

## C. Hardware video, on the test tree

Last, after A and B, with your work saved. It tries to get the video core that
Windows uses past the firmware's check
(`docs/video-iris-firmware-2026-12-24.md`). It can hang the video core, and
one earlier video trial of another kind locked up the laptop.

1. Reboot into "Ubuntu on SSD: test device tree".
2. Before opening any video or camera app:

       sudo bash ~/check-video.sh --late-core

   Up to three trials, about 2 minutes. It stops by itself when the core
   hangs. **Pass:** `RESULT: hardware H.264 decoding WORKS`, with 60 of 60
   frames identical; it then also tries HEVC, VP9 and an encode.
3. If it says that the core hung and names a next trial, reboot into the test
   tree and run the command it prints.
4. Afterwards reboot into the daily tree. If the laptop does not respond for
   2 minutes, hold the power button.

## D. Hardware-wrapped keys

Can the chip hold a secret (`docs/hardware-wrapped-keys-2026-12-24.md`)? Any
device tree; it does not touch the TPM. It can share the reboots of the other
parts.

1. `sudo bash ~/check-hwkey.sh`. **Pass:** `RESULT: hardware-wrapped keys work
   in this boot`.
2. After any later restart: `sudo bash ~/check-hwkey.sh restart`. **Pass:** same
   secret.
3. Shut down, wait 30 s, start again: `sudo bash ~/check-hwkey.sh poweroff`.
   **Pass:** same secret. This is the result that matters most.
4. If step 1 says that no key could be generated: at the GRUB menu press `e`,
   add `qcom_ice.use_wrapped_keys=1` to the `linux` line, start, and run
   `sudo bash ~/check-hwkey.sh --new`.
5. Last of all, with your work saved: `sudo bash ~/check-hwkey.sh --unpowered`.
   It may hang the laptop; if nothing responds for 2 minutes, hold the power
   button. The log keeps the last step before a hang.
6. Start Windows once afterwards. **Pass:** it starts as usual, without asking
   for the BitLocker recovery key.

## E. The TPM, read-only

Do this last, in a boot of its own, on the daily tree
(`docs/tpm-2026-12-24.md`). It talks to the TPM that BitLocker uses. It can
only read, but no one has done this on this laptop from Linux.

1. Have the BitLocker recovery key somewhere other than this laptop, and check
   that you can read it.
2. Start the daily tree and run it soon after login:

       sudo bash ~/check-tpm-read.sh

   It asks twice, and stops by itself when something is not as expected.
   **Pass:** `RESULT: the TPM answers read-only commands from Linux`, with both
   lockout lines "unchanged".
3. Restart and start Windows. **Pass:** it starts as usual, without asking for
   the recovery key. Then, in Windows, `tpmtool getdeviceinformation` still
   says "Is Initialized: True" and "Lockout Counter: 0".
4. If it stopped or something hung, do not run it again. Restart, start
   Windows, and send the log.

## Hand back

- `/var/log/glymur/tpm-read-*.txt` from E, and how Windows started.

- `/var/log/glymur/hwkey-*.txt` from D, and whether Windows started as usual.

- `/var/log/glymur/video-test-*.txt` from C.

- `/var/log/glymur/suspend-test-*.txt`, `ec-test-*.txt` and the speaker log.
- The output of B3 and B4, and whether F9 and F5 worked after a suspend (B5).
- The `bpp` line from A1.
- `~/k34-dark.txt` or photographs if it happened.
