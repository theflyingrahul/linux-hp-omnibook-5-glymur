# Linux runbook: linux-next with the upstream device tree, December 17, 2026

One boot to prove the board series as it will be posted, on an upstream
kernel, before it goes to the Qualcomm maintainers. Until now the upstream
DTS had only passed `dtbs_check`; every boot ran our qcom-next kernel with
our own device tree. The daily kernel (`-31`) is not touched.

| What | Source |
| --- | --- |
| Kernel | linux-next `next-20261216` (7.4.0-rc7), configured from `-31`'s `.config` (`scripts/linux/build-next-glymur.sh`) |
| Board series | the four patches prepared on 2026-12-15 (qcom.yaml, QSEECOM, the ATNA60KJ02 panel binding, the board DTS), the DTS now with the PMK8850 RTC (`qcom,uefi-rtc-info`) and DisplayPort on both USB-C ports, as HP's EliteBook X G2q has them upstream |
| EC | the EC series as it would go out as v3 (the six review fixes), and a separate patch adding the EC node and HP's four EC thermal zones |
| Device tree | linux-next's own `mahua-hp-omnibook-5-bf1xxx.dtb`, built in the tree (not our `dts/`) |
| Firmware | HP's firmware moves to `qcom/glymur/hp/` (lowercase, as the upstream DTS names it); `HP` stays as a link, so `-31` and older kernels still find it |

Package sha256 `764bf682…` (`patches/README.md`). Release
`7.4.0-rc7-next-20261216-glymur-n1`. The kit and the stick's new boot entry
are staged and verified; the stock "Try or Install Ubuntu" entry is still
first and unchanged.

## Install (on `-31`, now)

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

Check these lines:
- `moving HP's firmware to …/qcom/glymur/hp (HP kept as a link)`;
- `installing the linux-next test kernel 7.4.0-rc7-next-20261216-glymur-n1`,
  ending with `/boot/vmlinuz-next` and the DTB listed.

`-31` stays the kernel of "Ubuntu on SSD". Eject "UBUNTU 26_0", reboot and
choose **"Ubuntu on SSD: linux-next, upstream device tree (test)"** (after
"test device tree" in the menu). This entry shows the boot messages.

**If it hangs** (no login screen after 2 minutes), hold the power button,
boot "Ubuntu on SSD" and save `journalctl -b -1 -k > ~/next-dark.txt`.
Photograph the last lines on screen first.

## Checks (on the linux-next boot)

Everything the board DTS commit message claims, plus the EC:

1. **Basics:** `uname -r` ends in `-glymur-n1`; the panel, its brightness
   keys, keyboard, touchpad, touchscreen and the lid (close, open).
   `journalctl -k -b | grep -E "UBSAN|Oops|BUG:|WARNING:|deferred" | head`.
2. **GPU:** `bash ~/check-mesa.sh` (GNOME on the X2-85, glmark2).
3. **Battery and charging:** `cat /sys/class/power_supply/qcom-battmgr-bat/present`
   (mainline's driver: expect 1) and GNOME's battery; charger in and out.
4. **USB:** a stick in each USB-C port and in the hub; the USB-A port
   (the boot stick); the receiver (full speed) in a USB-C port.
5. **DisplayPort, the new part of the DTS:** the hub's HDMI in the left
   USB-C port, then the right one: `sudo bash ~/check-display.sh`. Pass:
   the monitor lights and GNOME extends the desktop on both ports, and a
   USB stick in the hub still works with the monitor on.
6. **The clock, the other new part:** `date` before NTP if you can catch
   it, then `sudo bash ~/check-rtc.sh`: `rtc0` with `driver=rtc-pm8xxx`,
   `rtc0 - system` within a few seconds.
7. **Wi-Fi, NVMe, camera:** connected, the system runs from NVMe, GNOME's
   camera app (after `systemctl --user restart wireplumber` if needed).
8. **Sound:** speakers and the two microphones (if sound is allowed).
9. **EC (v3 driver):**

       sudo bash ~/check-ec.sh
       ls /sys/class/leds/
       echo 1 | sudo tee /sys/class/leds/platform::kbd_backlight/brightness

   Fan and four thermistors read; F6 and F9 LEDs follow the desktop's
   mute; F5 changes the backlight and GNOME shows it; the last command
   now **fails** with "Device or resource busy" (v3: the level is
   read-only). `ls /sys/class/thermal/ | grep -c thermal_zone` and
   `grep -l ec-therm /sys/class/thermal/thermal_zone*/type`: the four EC
   zones exist.
10. **Shut down** normally (the EC flags are cleared on shutdown in v3).

The boot report (`/var/log/glymur/boot-*.txt`) is written as on every
boot.

## Hand back

- Which checks passed or failed, with any lines that look wrong.
- The boot report of the linux-next boot, the display and RTC test files.
- `~/next-dark.txt` and photographs if it hung.
