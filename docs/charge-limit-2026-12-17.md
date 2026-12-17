# Battery charge limit: "Maximise charge" stops charging, December 17, 2026

Kernel `7.4.0-rc5-glymur-31`, daily device tree, UPower 1.91.3, GNOME
Settings' battery options "Maximise charge" and "Preserve battery health".
The owner reported that the two seemed swapped: "Preserve" showed
charging, "Maximise" showed charging paused. Unsanitized logs are in
`.work/k31-2026-12-17/` (`chglim-test-*.txt`, `upower-history-rate.dat`).

## Summary

The options are not swapped. "Preserve battery health" works. "Maximise
charge" cannot switch the limit off: UPower writes start 0 and end 100, the
driver clamps start to its minimum of 50 and asks the firmware for "stop at
100, resume once the charge has dropped 50 points". If charging has already
stopped at a lower limit, it stays stopped until the battery is below 50%.
The firmware keeps that limit across reboots, while the driver reports 0/0
after every boot.

## How each layer handles it

**UPower** (1.91.3 source, `src/linux/up-device-supply-battery.c`,
`up_device_supply_battery_set_battery_charge_thresholds()`): disabling
writes `charge_control_start_threshold` = 0, then
`charge_control_end_threshold` = 100; enabling writes the configured start,
then end (here 75, 80). This battery has no `charge_types` file, so nothing
else is written. At startup UPower writes the thresholds only if its saved
state (`/var/lib/upower/charging-threshold-status`) is enabled; with
"Maximise" saved it writes nothing.

**`qcom_battmgr`** (qcom-next and `next-20261216` alike; linux-next only adds
`ffce9bb777f2`, which returns write errors):
- `BATTMGR_CHG_CTRL_LIMIT_EN` (0x48) always sends `enable = 1` with
  `target_soc` and `delta_soc`. Nothing ever sends `enable = 0`.
- Start is clamped to 50–95 and end to 55–100. Setting start computes
  `delta = end − start` against the cached end; setting end computes
  `delta = end − cached start`.
- On Glymur (the X1E80100 variant) the sysfs values are the driver's cache,
  never read back from the firmware. The cache starts from the
  `charge_limit_en`/`_end`/`_delta` nvmem cells, which our device trees do
  not declare, so it reads 0/0 after every boot.

**Firmware.** Qualcomm's `qcom,pmic-glink` binding defines the two values:
"the battery state of charge (SoC) threshold for stopping charging, and the
battery SoC delta required to restart charging". Qualcomm's Fenglin Wu, on
the 50% floor: "Setting the threshold at 50 ensures the battery always stays
above 50%", and on persistence: "these thresholds are stored in nvmem and
they won't be reset until battery is unplugged or completely drained"
(LKML, 2025-11-17). Val Packett's 2025 patch to make start 0 send
`enable = 0` was applied and then reverted at her request ("the disable bit
was acting rather strange").

**Where the firmware keeps it.** The PMK8850 SDAM block at 0x7e00 (SPMI
bus 0, SID 0) uses X1E's layout (`hamoa-pmics.dtsi`, `pmk8550_sdam_15`):
0x7e73 enable, 0x7e75 end, 0x7e76 delta. Read-only through
`/sys/kernel/debug/regmap/0-00/registers`.

## The test

Charger in (right or left USB-C port, PD), desktop idle, battery 81–84%.
Each step was sampled every 15 s for 75 s (`chglim-test-20261217T140737.txt`).

| Step | Written | sysfs start/end | SDAM en/end/delta | Battery |
| --- | --- | --- | --- | --- |
| S0 | nothing (after "Maximise" earlier) | 50/100 | 01/100/50 | Not charging, 0 W |
| S1 | start 95 | 95/100 | 01/100/5 | Charging within 15 s, ~40 W |
| S2 | UPower enable ("Preserve") | 75/80 | 01/80/5 | Not charging within 15 s (83% > 80%) |
| S3 | UPower disable ("Maximise") | 50/100 | 01/100/50 | stays Not charging, 0 W |
| S4 | start 95 | 95/100 | 01/100/5 | Charging within 15 s, ~37 W |

After a reboot the SDAM still read 01/100/5 while sysfs read 0/0, and the
battery charged (90%).

UPower's history shows the owner's sequence earlier the same boot: charging
at 30–43 W until 13:44:06, "pending-charge" from 13:44:07 (after
"Preserve"), still pending after switching back to "Maximise", until the
charger was unplugged. The first sample after a change can still show the
old state (S2's first sample read Charging), which may be what looked like
"Preserve shows charging".

## State of this laptop

The firmware limit is left at stop 100, resume below 95, which behaves like
full charging. GNOME shows "Maximise charge". Choosing "Maximise" again
re-arms "resume below 50"; until a driver fix, avoid toggling it, or write
`echo 95 | sudo tee /sys/class/power_supply/qcom-battmgr-bat/charge_control_start_threshold`
afterwards.

## Fixes to consider

1. **Driver, upstreamable:** treat start below the minimum (UPower's "no
   limit") as the smallest hysteresis instead of the largest: target 100,
   delta 5. That needs no `enable = 0`, whose firmware behaviour upstream
   found unreliable. To be argued against Qualcomm's "stays above 50%"
   reasoning, which is about a user-chosen low limit, not about "off".
2. **Device tree:** declare the PMK8850 SDAM cells and the pmic-glink
   `nvmem-cells`, so the driver reports the firmware's limit after a boot.
   The driver only reads end and delta when enable is set.
3. Whether Windows (HP's battery care) uses the same SDAM bytes, and what
   it leaves there, is not known.
