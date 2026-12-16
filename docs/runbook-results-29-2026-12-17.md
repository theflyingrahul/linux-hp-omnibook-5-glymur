# Kernel -29 results, December 17, 2026

`7.4.0-rc5-glymur-29` booted at 00:25 IST on the **test device tree**
(model `HP OmniBook 5 Laptop 16-bf1xxx (test)`, GRUB entry "Ubuntu on SSD:
test device tree"). Before that, `install-from-usb.sh` ran on `-28` (boot at
00:21) and rotated `/boot/glymur-dtb` to `-29`. The runbook is
`docs/linux-runbook-29-2026-12-16.md`. The test tree differs from the daily
tree only in the headset codec, Iris and SCMI polling, so the A steps below
were run on it. The daily tree still needs its own boot. Unsanitized logs
are in `.work/k29-2026-12-17/`.

No charger was connected (the UCSI supplies read `online=0`). The boot
stick was in the right USB-A port.

| Step | Result |
| --- | --- |
| **A0 clock** | **pass**. `rtc-pm8xxx` registered as `rtc0` and set the system clock at boot to 2026-12-16 18:55:18 UTC, 19 s fast. chrony stepped it by −18.86 s at 22 s. `glymur-rtc-hctosys@rtc0` finished. `RTCInfo` reads `07 00 00 00 fb 64 a1 57`, then eight zero bytes, as the installer wrote it. `RTC in local TZ: no` |
| A0 `--set` | `check-rtc.sh --set` failed at first: `hwclock` is not installed on Ubuntu 26.04 (`util-linux-extra`). After `apt install util-linux-extra`, `rtc0 - system` = 0 s. The offset change (under 30 s) is written to `RTCInfo` at shutdown, so the variable still showed `-26`'s offset |
| **A0 battery** | **fail, unchanged from `-28`**. `qcom-battmgr-bat` reads `present=0` with status `Discharging`, 11.80 V, −7.4 W, 94 cycles and energy full 59.52 Wh (design 59.16 Wh). UPower lists the battery, but its `present`, percentage and state lines are empty. The ACPI-bridge request is gone, so it was **not** the cause |
| A1 basics | The panel, keyboard, touchpad, touchscreen and Wi-Fi work (the owner is using the desktop). GNOME runs on the GPU with Mesa from `/opt/mesa-glymur` (`check-mesa.sh`). The speakers and microphone array are listed in WirePlumber (not played). No `UBSAN`, `Unbalanced`, `Oops`, `BUG:` or `WARNING:` lines. No SCMI timeouts. cpufreq `policy0` and `policy6` on `scmi` |
| A3 CPUCP mailbox | `17620000.mailbox` (hwirq 60, CPU 0): 1,038,835 → 1,064,385 in 10 s, about **2,555 a second** (`-28`: about 3,000). `17610000.mailbox`: 0. No `has channels above 2` warning. Every dynamic-debug line reads `irq status 0x1 enable 0x5` (10 lines in 2 s, rate-limited), so the source is channel 0 alone |
| A4 DT audit | `dt-audit-20261217T003210.txt`. Both USB-C controllers runtime-suspend after 60 s; a 1 GiB NVMe read and the eDP panel are fine while idle; no errors. GPU 310 MHz to 1.7 GHz, glmark2 14198, no GPU faults. EC: fan 2784 RPM, thermistors 46/49/47/37 °C. SCMI with `arm,no-completion-irq` set: idle 902/2208 MHz, busy 3418/4032 MHz |
| **A4 USB-A SuperSpeed** | **pass, 20 of 20** (`usb-test-20261217T003907.txt`). HP's PHY values read back (`0x158 = 0xa0`, `0x178 = 0x90`). The stick, the boot stick (SanDisk Ultra), read at 146 MB/s. After each device reset and each SuperSpeed port off/on it came back at SuperSpeed, with no link errors |
| A2 external monitor | not run (needs the hub and monitor) |
| A4 power key, USB-C ports, charging | not run (needs the owner) |
| B suspend, pstore, Iris | not run |

## The clock

The first boot with a working clock since this laptop arrived. Linux reads
the time from the PMK8850 counter plus `RTCInfo`'s offset, as HP's
EliteBook X G2q does. The time was 19 s fast at power-on. `-26` measured
the offset (1786159739 s) on 2026-11-22, 25 days earlier, so the counter
gains about 0.76 s a day (about 9 ppm). Two caveats:
- the counter may have been moved by Windows boots in between;
- the error, 18.86 s, is close to the GPS−UTC difference (18 s), but the
  offset was measured against UTC, so that looks like a coincidence.

The next sample (after the shutdown write of the corrected offset) settles
the drift rate. Still to check: Windows' clock at its next boot, with Wi-Fi
off.

## The battery

`present` is still 0 without the bridge request, so `-28`'s suspect is
cleared and the cause lies elsewhere. In the older qcom-next copy at
`~/src/linux-qcom-next-glymur`, `qcom_battmgr` on the X1E80100 path (which
`qcom,glymur-pmic-glink` uses) sets `present` only when a `BAT_INFO` reply
arrives with a valid length. But `BAT_INFO` also carries the cycle count and
design capacity, and both read correctly here. Check `-29`'s actual source
(the base moved on `-27`/`-28`) for a newer source of `present`.
