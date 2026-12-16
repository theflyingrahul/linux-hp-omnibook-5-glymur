# Kernel -30 results, December 17, 2026

`7.4.0-rc5-glymur-30` booted at 01:47 IST on the **test device tree**
(model `HP OmniBook 5 Laptop 16-bf1xxx (test)`, GRUB entry "Ubuntu on SSD:
test device tree"). `install-from-usb.sh` ran on `-29` (boot at 01:44) and
rotated `/boot/vmlinuz-glymur` and `/boot/glymur-dtb` to `-30`. The runbook
is `docs/linux-runbook-30-2026-12-17.md`. It puts the daily tree first, so
only the kernel-level steps (A0, A2, A1's log checks) were run on this boot;
the daily tree still needs its own boot. Unsanitized logs are in
`.work/k30-2026-12-17/`.

No charger was connected (`qcom-battmgr-bat` `Discharging`, the UCSI
supplies `online=0`). The boot stick was in the right USB-A port.

| Step | Result |
| --- | --- |
| **A0 battery** | **fail: the firmware reports no battery.** `present=0`. The one raw reply reads `battery property 2: value 0 result 0`, and there is no `battery presence not reported by firmware` line. So the reply is a success with value 0, not an error, and `upstream/qcom-next/0014` does not apply. By the runbook, the answer is in Windows' route through the ADSP's ACPI bridge (`0x10100`) |
| A0 clock | chrony had synchronised by the first command (1 min uptime, no step logged), so there is no "date before NTP". `rtc0 - system` = 0 s, 80 minutes after `-29`'s `--set` at 00:30: not the day-long drift sample the runbook wanted |
| **A0 `--set`** | **pass, without `hwclock`.** `hwclock` is installed since `-29`, so `--set` was run with `/usr/sbin` out of `PATH` to take the new path: `rtc0 set to 2026-12-16 20:20:02 UTC (RTC_SET_TIME)`, then `rtc0 - system` = 0 s. `RTCInfo` unchanged (`07 00 00 00 e8 64 a1 57`, eight zero bytes); an offset change under 30 s is written at shutdown |
| A1 basics (partly) | Boot report reads `7.4.0-rc5-glymur-30`. The owner was at the desktop. GNOME runs on the GPU with Mesa from `/opt/mesa-glymur` (`check-mesa.sh`). No `UBSAN`, `Unbalanced`, `Oops`, `BUG:` or `WARNING:` lines; no SCMI timeouts; cpufreq `policy0` and `policy6`. USB-A at 5 Gb/s, 0 errors, HP's PHY values read back |
| A1 speakers | not played (the owner's call). WirePlumber lists "Internal Speakers" (muted). One `SWR bus clsh detected` on `6c80000.soundwire` at 01:48:27, during login, and `swrm_wait_for_frame_gen_enabled: link status not disconnected` on `6a80000.soundwire` at probe. No write-FIFO overflow |
| **A2 polling cost** | **The interrupts follow the interval.** `apss_cpucp_mbox` (hwirq 60): 2,583 a second at the default 2 ms, **9 a second** at 1000 ms. Battery `power_now`, one minute each, desktop idle, screen on: 4.73 W at 2 ms, 4.37 W at 1000 ms (−0.36 W). The power was already falling slowly through both minutes, and after restoring 2 ms (2,181 a second) it rose to 7.2 W with an idle CPU (backlight 2047), so the 0.36 W is an upper bound with an unknown share from drift. A first attempt wrote nothing (a shell mistake) and is not counted |
| A3 external monitor | not run (needs the daily tree, the hub and the monitor) |
| A4 power key, USB-C ports, charging, USB-A stress | not run (needs the owner, and the daily tree) |
| B suspend, pstore, Iris | not run |

## Notes

- **Battery.** `-27` read `present=1` and `-28` to `-30` read 0, all with
  qcom-next's presence query. On `-30` the reply's result word is 0. The
  firmware answers the query and says no battery, so `-30`'s fix guards
  the wrong case. All other battery properties (voltage, power, cycles,
  energy) read normally.
- **Memory-latency polling.** At 1000 ms the DDR, LLCC and DDR-QoS devfreq
  devices still showed CPUCP-chosen frequencies (DDR 4761 MHz, LLCC
  1211 MHz), as expected: only the read-back slows. Whether the saving is
  real needs a longer A/B run (several minutes each, alternating) on a
  quiet desktop.
