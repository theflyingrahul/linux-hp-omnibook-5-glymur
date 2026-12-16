# Linux runbook for kernel -30, December 17, 2026

`-30` follows `-29`'s test-tree boot (`docs/runbook-results-29-2026-12-17.md`).
On that boot the clock worked from power-on, and USB-A held SuperSpeed 20 of
20 times. The battery still read `present=0`. The base is unchanged
(qcom-next `e5860b907829`; it has not moved since).

| Change | For | Tested by |
| --- | --- | --- |
| `upstream/qcom-next/0014`: the battery-presence reply is checked (length and result), and a firmware error keeps the battery present, as before qcom-next asked for it | `present=0` on `-28` and `-29` | A0 |
| `glymur-bringup/0009`: the raw presence reply (property, value, result) under dynamic debug | what HP's firmware answers | A0 |
| `backports/0112–0113`, two stable SoundWire fixes from linux-next (`next-20261216`). Glymur's device tree marks most ports' `offset2` unset (`0xff`), and the driver wrote that 255 into the port registers | `-28`'s speaker failure on one boot (write-FIFO overflows, `clsh` errors) | A1 |
| `check-rtc.sh --set` works without `hwclock` (Ubuntu 26.04 does not install `util-linux-extra`) | `-29`'s failed `--set` | A0 |

The CPUCP mailbox's 2,555 interrupts a second are explained without a kernel
change. Qualcomm's memory-latency devfreq driver reads 10 CPUCP monitors
(4 DDR, 3 LLCC, 3 DDR QoS) every 2 ms, one SCMI round trip each. The CPUCP
votes on its own; the kernel only reads the votes back for statistics. A2
measures what the polling costs.

The daily tree has not booted since `-27`, so it comes first. "Ubuntu on
SSD: previous kernel" boots `-29`. Package sha256: see `patches/README.md`
(`ed2fb5b5…`). The kit is staged and verified; the stick's `grub.cfg` is
unchanged. The stick has about 116 MB left, less than one more kernel.

## Install (on the installed kernel, now)

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

It checks every file against `SHA256SUMS`, installs `7.4.0-rc5-glymur-30`
and copies the check scripts to your home directory. `RTCInfo` exists, so
it is left alone. Eject "UBUNTU 26_0" in Files, then reboot into **"Ubuntu
on SSD"**.

**If the screen stays dark** or nothing responds after 2 minutes, hold the
power button and boot "Ubuntu on SSD: previous kernel" (`-29`). Then save
`journalctl -b -1 -k > ~/k30-dark.txt`.

## A. Daily device tree ("Ubuntu on SSD")

0. **Battery and clock, right after login** (before NTP corrects the clock):

       date
       echo 'file qcom_battmgr.c +p' | sudo tee /sys/kernel/debug/dynamic_debug/control
       cat /sys/class/power_supply/qcom-battmgr-bat/present
       echo 'file qcom_battmgr.c -p' | sudo tee /sys/kernel/debug/dynamic_debug/control
       journalctl -k -b | grep -E "battery property|battery presence" | sort | uniq -c
       upower -i "$(upower -e | grep -i bat | head -1)" | grep -E "present|percentage|state"
       sudo bash ~/check-rtc.sh

   **Battery:** note `present`, the `battery property 2: value … result …`
   lines and any `battery presence not reported by firmware` line.
    - `result` not 0: the firmware does not implement the property, and
      `present` is now 1 (the fix);
    - `result 0` and `value 0`: the firmware says there is no battery. Then
      the answer is in Windows' route, which asks the ADSP's ACPI bridge
      (`0x10100`) instead.

   **Clock:** `date` right before NTP, and `check-rtc.sh`'s `rtc0 - system`.
   That is the second drift sample, about a day after `-29`'s `--set`
   (`-29`: 0.76 s a day). Once `timedatectl` says `synchronized: yes`:

       sudo bash ~/check-rtc.sh --set

   It now sets `rtc0` without `hwclock`. **At the next Windows boot**, check
   Windows' clock before it reaches a time server (Wi-Fi off).
1. **The basics**, as in `-29`'s A1: the boot report reads
   `7.4.0-rc5-glymur-30`; panel, keyboard, touchpad, touchscreen, Wi-Fi;
   GNOME on the GPU (`bash ~/check-mesa.sh`). **Play sound through the
   speakers** (if sound is allowed), and if they are silent:

       journalctl -k -b | grep -iE "swr|soundwire|wsa884x|clsh" | head -40

   Then:

       journalctl -k -b | grep -E "UBSAN|Unbalanced|Oops|BUG:|WARNING:" | head
       journalctl -k -b | grep -iE "arm-scmi|timed out" | head
       ls /sys/devices/system/cpu/cpufreq/

2. **What the memory-latency polling costs** (on battery, charger out, the
   desktop idle, screen on):

       grep . /sys/class/devfreq/*/polling_interval
       grep cpucp /proc/interrupts; sleep 10; grep cpucp /proc/interrupts
       for i in $(seq 12); do cat /sys/class/power_supply/qcom-battmgr-bat/power_now; sleep 5; done
       for f in /sys/class/devfreq/*/polling_interval; do echo 1000 | sudo tee "$f"; done
       grep cpucp /proc/interrupts; sleep 10; grep cpucp /proc/interrupts
       for i in $(seq 12); do cat /sys/class/power_supply/qcom-battmgr-bat/power_now; sleep 5; done
       grep -h . /sys/class/devfreq/*/cur_freq

   Expected: about 2,500 interrupts a second at the default interval (2),
   about 10 at 1000. Note both rates and both minutes of `power_now`. The
   CPUCP keeps voting either way; only the read-back slows. A reboot
   restores the default.
3. **External monitor in the daily tree** (`-29`'s A2, not run): the hub's
   HDMI in the left USB-C port, then the right one:

       sudo bash ~/check-display.sh

   **Pass:** `DP-1` (left) and `DP-2` (right), GNOME extends the desktop,
   unplug and replug work, and a USB stick in the hub still works.
4. **The rest of `-28`'s A2 to A5:** the power key (`libinput debug-events`
   on `pmic_pwrkey`), USB on each USB-C port with the receiver and the USB-C
   stick, and `sudo bash ~/charging-watch.sh` (`docs/linux-runbook-28-2026-12-15.md`).
   USB-A SuperSpeed passed on `-29`; `sudo bash ~/check-usb.sh --ss-stress`
   once more on the daily tree, if there is time.

## B. Test device tree (optional)

As `-29`'s B: suspend with the charger in (the `-23` runbook's A7, from a
text console), the EFI pstore crash test (`-28`'s D), and Iris
(`bash ~/check-video.sh`).

## Hand back

- Which steps you ran; A0's lines (`present`, the `battery property`
  lines, `date` before NTP, `rtc0 - system`); A2's two interrupt rates and
  two `power_now` minutes; whether the speakers played.
- `/var/log/glymur/rtc-test-*.txt` and the display test files.
- Whether Windows' clock was right afterwards.
- Any photographs, and `~/k30-dark.txt` if it happened.
