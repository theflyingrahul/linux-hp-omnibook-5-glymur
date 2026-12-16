# Linux runbook for kernel -29, December 16, 2026

`-29` follows `-28`'s boots (`docs/runbook-results-28-2026-12-16.md`):
the battery read `present=0`, the clock still failed, and an external
monitor worked for the first time on the A/V tree. It moves to qcom-next's
snapshot of 2026-12-16 (`e5860b907829`, still Linux 7.4-rc5; only the
RPMh regulator code changed). It reads the clock the way HP's EliteBook X
G2q does (`docs/rtc-2026-12-16.md`).

| Change | For | Tested by |
| --- | --- | --- |
| The clock: the PMK8850 RTC with its offset in Qualcomm's `RTCInfo` UEFI variable, as on HP's EliteBook X G2q (`qcom,uefi-rtc-info`), as `rtc0`. The installer creates `RTCInfo` once | the right time from power-on, in UTC, without touching Windows' clock | A0 |
| No more ACPI-bridge request (`glymur-bringup/0007` archived) and no `rtc-qcom-glink` | the battery's `present=0` on `-28` | A0 |
| DisplayPort over both USB-C ports in the daily tree, as `-28`'s A/V tree ran it | external monitors every day | A2 |
| Test tree: SCMI polling back (`arm,no-completion-irq`) | the CPUCP never rings for performance replies (`-28` B1) | B |
| CPUCP mailbox: a warning if a channel above 2 signals, and the interrupt status under dynamic debug (`glymur-bringup/0008`); the boot report counts the interrupts | `-28`'s 3000 interrupts a second | A3 |
| HP's USB-A PHY values in the daily tree (20 of 20 on `-23` and `-27`'s test tree) | USB-A SuperSpeed as Windows sets it up | A4 |
| One test tree: the A/V tree merged into it (it adds Iris); the `i2c5` scan, which found nothing, is gone. The USB stick's "A/V test device tree" entry is removed | fewer trees | B |

`-28`'s daily entry was never booted, so the daily tree comes first again.
"Ubuntu on SSD: previous kernel" boots `-28`. Package sha256: see
`patches/README.md` (`0c827a95…`). The kit and the stick's new
`grub.cfg` are staged and verified.

## Install (on the installed kernel, now)

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

It checks every file against `SHA256SUMS`, installs `7.4.0-rc5-glymur-29`
and copies the check scripts to your home directory. **For the clock**, it
also:
- **creates `RTCInfo`:** it prints `RTCInfo created: 07 00 00 00 fb 64 a1
  57 00 00 00 00 00 00 00 00`. That is the offset measured on `-26`; the
  last eight bytes stay zero, so Windows keeps ignoring the variable;
- **switches Linux back to UTC:** it prints `RTC time is read and written
  as: UTC`. `-28` had set local time.

Check both lines, eject "UBUNTU 26_0" in Files, then reboot into **"Ubuntu
on SSD"**.

**If the screen stays dark** or nothing responds after 2 minutes, hold the
power button and boot "Ubuntu on SSD: previous kernel" (`-28`). Then save
`journalctl -b -1 -k > ~/k29-dark.txt`.

## A. Daily device tree ("Ubuntu on SSD")

0. **Battery and clock, right after login** (before NTP corrects the clock;
   `timedatectl` says `System clock synchronized: no` until then):

       date
       cat /sys/class/power_supply/qcom-battmgr-bat/present
       upower -i "$(upower -e | grep -i bat | head -1)" | grep -E "present|percentage|state"
       sudo bash ~/check-rtc.sh

   **Pass, battery:** `present` is `1` and GNOME shows the battery again.
   Then the ACPI-bridge request was the cause on `-28`.

   **Pass, clock:**
    - `date` was right (in local time, IST) before NTP synchronised;
    - `check-rtc.sh` lists `rtc0` with `driver=rtc-pm8xxx` and `hctosys`
      or the service line `system clock set from /dev/rtc0`;
    - `rtc0 - system` is within a few seconds.

   If `rtc0` is missing, look for `pm8xxx` in the script's kernel lines (an
   `-ENOENT` means `RTCInfo` was not created).

   Once `timedatectl` says `synchronized: yes`:

       sudo bash ~/check-rtc.sh --set

   It sets the RTC from NTP's time and shows `RTCInfo` again (a change
   under 30 s is written at shutdown). **At the next Windows boot**, check
   that Windows' clock is still right before it reaches a time server
   (Wi-Fi off): Linux no longer writes anything Windows reads.
1. **The basics**, as in `-28`'s A1: the newest boot report reads
   `7.4.0-rc5-glymur-29`; the panel, keyboard, touchpad, touchscreen and
   Wi-Fi work; the speakers and microphones (if sound is allowed); GNOME
   on the GPU (`bash ~/check-mesa.sh`). Then:

       journalctl -k -b | grep -E "UBSAN|Unbalanced|Oops|BUG:|WARNING:" | head
       journalctl -k -b | grep -iE "arm-scmi|timed out" | head
       ls /sys/devices/system/cpu/cpufreq/

2. **External monitor, now in the daily tree:** the monitor on the hub's
   HDMI, the hub in the left USB-C port, then the right one:

       sudo bash ~/check-display.sh

   after each. **Pass:** `DP-1` (left) and `DP-2` (right) as on `-28`'s
   A/V tree, GNOME extends the desktop, unplug and replug work. Also
   check that a USB stick in the hub still works with the monitor on.
3. **CPUCP mailbox interrupts:**

       grep cpucp /proc/interrupts; sleep 10; grep cpucp /proc/interrupts
       journalctl -k -b | grep -i cpucp
       echo 'file qcom-cpucp-mbox.c +p' | sudo tee /sys/kernel/debug/dynamic_debug/control
       sleep 2
       echo 'file qcom-cpucp-mbox.c -p' | sudo tee /sys/kernel/debug/dynamic_debug/control
       journalctl -k -b | grep 'irq status' | sed 's/.*irq status/irq status/' | sort | uniq -c

   Note the counts 10 s apart (`-28`: about 3000 a second on
   `mailbox@17620000`), any `has channels above 2` warning, and the
   `irq status … enable …` lines.
4. **`-28`'s A2 to A5**, which never ran:
    - `bash ~/check-dt-audit.sh`;
    - the power key (`libinput debug-events` on `pmic_pwrkey`);
    - USB on each port with the receiver and the USB-C stick, and
      `sudo bash ~/check-usb.sh --ss-stress` for USB-A, now with HP's PHY
      values in the daily tree (the script reads them back);
    - `sudo bash ~/charging-watch.sh`.

   The steps are in `docs/linux-runbook-28-2026-12-15.md`.

## B. Test device tree (optional)

The test tree now differs from the daily tree only in the headset codec
and Iris (the A/V tree is merged into it). Boot it only for:
- **suspend, with the charger in:** from a text console (Ctrl+Alt+F3),
  the `-23` runbook's A7 10-minute cycle. If it freezes, save
  `journalctl -b -1 -k | tail -200 > ~/suspend-freeze-k29.txt` after the
  reboot;
- **`-28`'s section D,** the EFI pstore crash test, if you want it;
- **Iris**, if you want: `bash ~/check-video.sh` (still expected to fail
  in the firmware). If GNOME's camera app finds no camera, run
  `systemctl --user restart wireplumber`.

## Hand back

- Which steps you ran, A0's lines (battery `present`, `date` before NTP,
  `check-rtc.sh`'s `rtc0 - system`), and A3's counts.
- `~/dt-audit-*.txt`, `/var/log/glymur/rtc-test-*.txt` and the display
  test files.
- Whether Windows' clock was right afterwards.
- Any photographs, and `~/k29-dark.txt` or `~/suspend-freeze-k29.txt` if
  either happened.
