# Linux runbook for kernel -31, December 17, 2026

`-31` follows `-30`'s test-tree boot (`docs/runbook-results-30-2026-12-17.md`).
There the battery firmware answered qcom-next's presence query with `value 0
result 0`, a successful "no battery", while the battery was fitted and
reporting. Windows, on the same firmware, sees the battery (`GD03059XL`)
through HP's ACPI bridge. The base is unchanged (qcom-next `e5860b907829`).

| Change | For | Tested by |
| --- | --- | --- |
| `upstream/qcom-next/0015`: revert qcom-next's FROMLIST presence query; the battery is present once `BAT_INFO` answers, as in mainline and linux-next | `present=0` on `-28` to `-30` | A0 |
| `-30`'s presence check and its debug line archived | they guarded a case that did not happen | — |
| `backports/0114` (linux-next, `Cc: stable`): the notification request takes the battery manager's lock | a race over the shared reply state | A0 |
| `check-memlat-power.sh`: an alternating A/B of the memory-latency read-back interval, several minutes a window | `-30`'s one-minute reading (at most −0.36 W) mixed with drift | A2 |

The daily tree has still not booted since `-27`, so it comes first.
"Ubuntu on SSD: previous kernel" boots `-30`. Package sha256 `172bd5c3…`
(`patches/README.md`); the kit is staged and verified, and the stick's
`grub.cfg` is unchanged.

## Install (on the installed kernel, now)

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

It installs `7.4.0-rc5-glymur-31` and copies the check scripts, including
the new `check-memlat-power.sh`, to your home directory. Eject "UBUNTU 26_0"
in Files, then reboot into **"Ubuntu on SSD"**.

**If the screen stays dark** or nothing responds after 2 minutes, hold the
power button and boot "Ubuntu on SSD: previous kernel" (`-30`). Then save
`journalctl -b -1 -k > ~/k31-dark.txt`.

## A. Daily device tree ("Ubuntu on SSD")

0. **Battery, right after login:**

       cat /sys/class/power_supply/qcom-battmgr-bat/present
       upower -i "$(upower -e | grep -i bat | head -1)" | grep -E "present|percentage|state"
       journalctl -k -b | grep -iE "battmgr|pmic_glink" | head

   **Pass:** `present` is `1`, UPower shows the percentage and state, and
   GNOME's top bar shows the battery again. Then plug the charger in and
   out once: the state should follow (`charging`, `discharging`).

   **Clock:** `date` before NTP if you can catch it, and `sudo bash
   ~/check-rtc.sh` for `rtc0 - system` (the first sample about a day after
   `-29`'s `--set`, if this boot is a day later).
1. **The basics**, as in `-30`'s A1, plus **the speakers**: play a sound
   (if sound is allowed). If they are silent:

       journalctl -k -b | grep -iE "swr|soundwire|wsa884x|clsh" | head -40

2. **Memory-latency polling, longer A/B** (on battery, charger out, the
   desktop idle, screen on and at a fixed brightness, nothing else running;
   about 20 minutes):

       sudo bash ~/check-memlat-power.sh

   It alternates the default interval and 1000 ms, three minutes each,
   three times, and prints each window's interrupt rate and mean power.
   Note the six lines. A saving that shows in every cycle is real.
3. **External monitor in the daily tree** (`-29`'s A2, still not run):
   the hub's HDMI in the left USB-C port, then the right one:

       sudo bash ~/check-display.sh

   **Pass:** `DP-1` (left) and `DP-2` (right), GNOME extends the desktop,
   unplug and replug work, and a USB stick in the hub still works.
4. **The rest of `-28`'s A2 to A5:** the power key (`libinput
   debug-events` on `pmic_pwrkey`), USB on each USB-C port with the
   receiver and the USB-C stick, and `sudo bash ~/charging-watch.sh`
   (`docs/linux-runbook-28-2026-12-15.md`).

## B. Test device tree (optional)

As `-29`'s B: suspend with the charger in (the `-23` runbook's A7, from a
text console), the EFI pstore crash test (`-28`'s D), and Iris
(`bash ~/check-video.sh`).

## Hand back

- Which steps you ran; A0's `present` and UPower lines; whether the
  speakers played; A2's six lines (or the log,
  `/var/log/glymur/memlat-power-*.txt`).
- The display test files.
- Any photographs, and `~/k31-dark.txt` if it happened.
