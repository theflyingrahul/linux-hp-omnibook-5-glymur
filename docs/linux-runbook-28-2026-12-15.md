# Linux runbook for kernel -28, December 15, 2026

`-28` follows `-27`'s first boots (`docs/runbook-results-27-2026-12-15.md`).
It moves to qcom-next's newest snapshot, `0abb9e44ed4a`
(`qcom-next-7.4-rc5-20261215`), still Linux 7.4-rc5. All 54 patches carry
over, two of them reworked. Three small patches fix build errors in the new
base's ICE and TEE code (`patches/README.md`, "Base move for `-28`"). The
clock now reads the time the way Windows does (`docs/rtc-2026-12-15.md`).

| Change | For | Tested by |
| --- | --- | --- |
| qcom-next snapshot of 2026-12-15 | staying in step with Qualcomm | A1, everything |
| Daily tree: the GPU's 1.35 GHz cap is gone (1.55 and 1.7 GHz, as `-27`'s test tree passed) | GPU speed, the upstream board series | A2 |
| `scmi-cpufreq` and the SCMI performance domain built in, as in arm64's defconfig | CPU frequency scaling without the polling workaround | B1 |
| Test tree: SCMI still without `arm,no-completion-irq` | dropping the workaround | B1 |
| `check-dt-audit.sh`: the USB-C controllers may now idle during its USB-C step | the shared rails | A2 |
| The clock: `rtc-qcom-glink` asks the ADSP's ACPI bridge for the time, as Windows' `_GRT` does (`glymur-bringup/0007`), and a boot service sets the system clock from it. Linux may also set it (`allow-set-time`), as Windows' `_SRT` does | the right time from power-on, kept in step | A0 |
| ICE and the TEE built in, as in arm64's defconfig (the new base's ICE code does not build as modules) | building at all; nothing here uses ICE | A1 |

The daily entry has still never run on 7.4-rc5, so it comes first.
"Ubuntu on SSD: previous kernel" boots `-27`. Package sha256: see
`patches/README.md`.

## Install (on the installed kernel, now)

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

It checks every file against `SHA256SUMS`, installs `7.4.0-rc5-glymur-28`
and copies the check scripts (`check-scmi-raw.sh` is new) to your home
directory. Eject "UBUNTU 26_0" in Files, then reboot into **"Ubuntu on
SSD"** (the daily device tree).

It also installs the clock service (a udev rule,
`glymur-rtc-hctosys@.service` and `/usr/local/sbin/glymur-rtc-hctosys`).
Windows keeps the hardware clock in local time, so the installer runs
`timedatectl set-local-rtc 1` and prints `RTC time is read and written as:
local`. Check that line before rebooting: from `-28` Linux also sets this
clock, and with `UTC` it would move Windows' time by 5.5 hours.

It also lifts three blocks you dropped on 2026-12-15, back to Ubuntu's
defaults:
- EFI pstore is on (an `/etc/modprobe.d` option; `-28` still builds it
  default-off). After a kernel crash the log lands in a UEFI variable.
  At the next boot `systemd-pstore` moves it to `/var/lib/systemd/pstore/`
  and deletes the variable.
- The `grub-install` diversion is removed and the grub and shim packages
  are no longer held. Ubuntu's packages run `grub-install` only where GRUB
  was installed before, so upgrades still leave the EFI partition alone.
- fwupd is unmasked; it only checks for updates. Nothing is flashed until
  you run `fwupdmgr update`.

Have the BitLocker recovery key at hand before running `grub-install`, a
firmware update or Fedora's installer. A new boot entry, a firmware update
or Windows started from GRUB can make BitLocker ask for the key. Starting
Windows from the firmware's own boot menu (F9) avoids the last of these.

**If the screen stays dark** or nothing responds after 2 minutes, hold the
power button and boot "Ubuntu on SSD: previous kernel" (`-27`). Then save
`journalctl -b -1 -k > ~/k28-dark.txt`.

## A. Daily device tree ("Ubuntu on SSD")

0. **The clock, right after login**, before NTP corrects it
   (`timedatectl` shows `System clock synchronized: no` until then):

       date
       journalctl -b -k | grep -i "rtc\|acpi bridge"
       systemctl status 'glymur-rtc-hctosys@*' --no-pager
       sudo cat /sys/class/rtc/rtc0/date /sys/class/rtc/rtc0/time

   **Pass:** the kernel log says `time from the ADSP's ACPI bridge
   service`, `rtc0` shows the same date and time as Windows' clock (local
   time), the service says `system clock set from /dev/rtc0`, and `date`
   was right before NTP synchronised. The new boot report's file name
   carries today's date instead of `20261002T2306…`. For the raw reply:

       echo 'module rtc_qcom_glink +p' | sudo tee /sys/kernel/debug/dynamic_debug/control
       sudo cat /sys/class/rtc/rtc0/time; sudo dmesg | grep -i "abd" | tail -5

   If the log says `no ACPI bridge time (...)`, note the number in the
   brackets; the clock is then as wrong as before.

   **Setting the clock** (from `-28` the device tree has `allow-set-time`):
   once `timedatectl` shows `System clock synchronized: yes`, run

       sudo hwclock --systohc && sudo hwclock --show; date

   Both lines should show the same local time, with no error. From then
   on the kernel also keeps the RTC in step every 11 minutes while NTP is
   synchronised, in local time because of `set-local-rtc 1`. At the next
   Windows boot, check that Windows' clock is right before it reaches a
   time server (for example with Wi-Fi off).
1. **The basics:**
    - the newest boot report reads `7.4.0-rc5-glymur-28`:

          sudo less "$(ls -t /var/log/glymur/boot-*.txt | head -1)"

    - the panel, keyboard, touchpad, touchscreen and Wi-Fi work;
    - a sound plays on the speakers, and the microphones record (if sound
      is allowed);
    - GNOME runs on the GPU (`bash ~/check-mesa.sh`).

   Then:

       journalctl -k -b | grep -E "UBSAN|Unbalanced|Oops|BUG:|WARNING:" | head
       journalctl -k -b | grep -iE "arm-scmi|timed out" | head
       ls /sys/devices/system/cpu/cpufreq/

   The first should print nothing. The second should show no "timed out"
   (this entry keeps the polling workaround), and the third should list
   one `policy*` directory per CPU cluster. Then the lifted blocks:

       cat /sys/module/efi_pstore/parameters/pstore_disable /sys/module/pstore/parameters/backend
       systemctl is-enabled fwupd.service fwupd-refresh.timer; fwupdmgr get-devices | head -30
       dpkg-divert --list /usr/sbin/grub-install; apt-mark showhold

   Expect `N` and `efi_pstore`, then no `masked`, then fwupd's device
   list (note whether it lists the system firmware as updatable). The
   diversion and hold lines should print nothing.
2. **The device tree audit:**

       bash ~/check-dt-audit.sh

   **What to look for:**
    - the GPU now reaches 1700000000 under glmark2, and 1850000000 is not
      in the available list;
    - `arm,no-completion-irq: set`, and both CPU policies show a higher
      `cur` when busy than when idle;
    - `vreg_l2f0` at 936000 µV, and the rails `docs/dt-audit-2026-12-15.md`
      keeps on show `enabled`;
    - **USB-C idle:** after the 60 s, `a600000.usb` and `a800000.usb` (and
      their `xhci-hcd` children) show `runtime=suspended`. If they still
      show `active`, note it: then the idle case was not reached again.
      "NVMe read OK", the panel normal, and no NVMe, PCIe or eDP lines.
      Afterwards, plug a USB device into each USB-C port if you have one.
3. **Power key, one press logged for two on `-27`:**

       ev=$(grep -A5 'pmic_pwrkey' /proc/bus/input/devices | grep -o 'event[0-9]*' | head -1)
       sudo libinput debug-events --device /dev/input/$ev

   (or `sudo evtest` and pick `pmic_pwrkey`). Press briefly, close GNOME's
   dialog, then hold 2 s. Note each `KEY_POWER` pressed/released line.
   Install `libinput-tools` or `evtest` first if missing.
4. **USB**, with the accessories at hand:
    - the Dell receiver plugged straight into each USB-C port (not through a
      hub), and the USB-C stick in each, with `sudo bash ~/check-usb.sh`
      after each;
    - `sudo bash ~/check-usb.sh --ss-stress` for the boot stick on USB-A
      with Linux's PHY values. The test tree passed 20 of 20 with HP's on
      `-27`.
5. **Charging:** `sudo bash ~/charging-watch.sh` (unplug and replug).

## B. Test device tree ("Ubuntu on SSD: test device tree")

1. **SCMI without the workaround, `scmi-cpufreq` built in:** on `-27` the
   performance protocol timed out at 7.6 s, when `scmi-cpufreq` loaded as a
   module. Now it probes right after the CPUCP mailbox, as on other Glymur
   machines.

       journalctl -k -b | grep -iE "arm-scmi|scmi-cpufreq|timed out" | head -20
       ls /sys/devices/system/cpu/cpufreq/

   **Pass:** no "timed out", and the cpufreq policies exist. Then run
   `bash ~/check-dt-audit.sh` for the busy/idle numbers (skip its USB-C
   step with Enter if A2 already covered it).

   **Fail** (timeouts again, no policies): run

       bash ~/check-scmi-raw.sh

   It sends single read-only SCMI commands with and without the mailbox
   interrupt and counts the interrupts. It tells a lost interrupt from a
   slow firmware, which decides the next step. If the boot hangs before the
   desktop, hold the power button; the daily entry keeps the workaround.
2. **Headset** (when sound is allowed): `-27`'s codec driver carries
   Qualcomm's newer jack detection, not yet run.

       journalctl -k -b | grep -iE "wcd9378|sdca" | head -20

   Then `sudo bash ~/check-headset.sh` with the headphones worn the right
   way round, plug and unplug once, and note whether the jack state
   changes. Then count the storm `-26` showed:

       journalctl -k -b | grep -c "MAX_RETRY on alert read"

3. **Suspend, last, with the charger in:** from a text console
   (Ctrl+Alt+F3), run the `-23` runbook's A7 10-minute cycle. If it comes
   back, repeat it once on battery. If it freezes, save
   `journalctl -b -1 -k | tail -200 > ~/suspend-freeze-k28.txt` after the
   reboot.

## C. A/V test device tree (optional)

Only the external display is new here (`-27` ran the rest):
`sudo bash ~/check-display.sh`, with a monitor on one USB-C port, then the
other. If it hangs, hold the power button. If GNOME's camera app finds no
camera, run `systemctl --user restart wireplumber`.

## D. EFI pstore crash test (optional, last)

This checks that a crash log reaches the UEFI variables through
Qualcomm's TrustZone variable service, and that it is cleaned up
afterwards. It crashes the kernel on purpose; save your work first.

    sudo sync; echo c | sudo tee /proc/sysrq-trigger

The screen freezes. Hold the power button and boot "Ubuntu on SSD" again.
Then:

    sudo ls -l /var/lib/systemd/pstore/*/
    ls /sys/firmware/efi/efivars | grep -c dump-type

**Pass:** a directory holding `dmesg.txt` (or `dmesg-efi_pstore-*`
files) that ends with the `sysrq` crash, and `0` (the variables were deleted). If there is no
directory, the write at crash time failed. That loses nothing; note it.

## Hand back

- Which steps you ran, A0's lines, and the `~/dt-audit-*.txt` and
  `~/scmi-raw-*.txt` files.
- Any photographs.
- `~/k28-dark.txt` or `~/suspend-freeze-k28.txt`, if either happened.

B1 decides the last open line of the upstream board series. If it passes,
the SCMI property leaves the daily tree and the upstream DTS, and the
series waits only on A1/A2 and your Signed-off-by.
