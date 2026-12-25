# Power, battery, charger, thermals, CPU speed (kernel -34, test tree, battery, 2026-12-25 06:47-07:00)

Observation only; no setting changed. Other sessions ran NPU, video and web jobs, so each number says how clean it is.
Source was read from the laptop's older tree (`a47c4c5aa`) and, where named, from qcom-next on GitHub. lore refused
automated access; Patchwork worked. Three small test programs were built in the scratchpad (`cpuload`, `mul`, `barr`).

## 1. An interrupt storm has disabled CPU 0 since 06:39:51 (highest value)

Observed:
- `/proc/interrupts` line 226, `msm_mdss 12 dp_display_isr`: 69,400-70,100 a second, all on CPU 0, over 60 million in total.
  The total divided by the rate puts the start at about 06:39:50.
- Journal: 06:39:48 the USB-C hub (with its stick) disconnects; 06:39:51 `msm_dp_ctrl_push_idle: PUSH_IDLE pattern timedout`,
  the only such line in the kernel journal kept on disk. All external DP connectors now read `disconnected`.
- `af54000.displayport-controller` (DP0) is still runtime-active with use count 2, although nothing is connected.
- The same Python loop: CPU 0 1.27 M/s, CPU 1 34.7 M/s, CPU 7 71.5 M/s. **CPU 0 has about 4 % of its speed left.**
- `perf stat`: CPU 0 runs 9.0 G kernel cycles in 3 s (never halts, about 3 GHz); CPU 1 runs 0.27 G.
- CPU cluster 0 spent 0.0 % in cluster idle and the system domain 0.0 %; cluster 1 reached 56 % in the quietest window.
- `mpstat` shows CPU 0 91 % idle: interrupt time is not accounted, so ordinary tools hide this.

**Correction, later the same day:** a trace shows "video ready", not "PLL unlocked". The next paragraph is wrong; see
`docs/displayport-interrupt-storm-2026-12-25.md`.

Inferred, not proved (the DP status register was not read): the DP PHY PLL "unlocked" interrupt stays asserted after the
unplug. qcom-next `c36f05a868` (2026-12-18, "don't forward PLL_UNLOCK_DET to the AUX interrupt handler") is in `-34`
(its strings are in `msm.ko`). With the link off it only writes a debug message and returns "handled". Before it, the
handler returned "none", which prints an error and lets the kernel switch off a stuck interrupt. The missing piece is
probably that DP0 is not powered down, or the bit not masked, after the failed unplug.

Unknown: whether every unplug does it, or only one with PUSH_IDLE timing out; power cost (no clean before/after pair).

Next: (a) unplug test: read line 226 twice, before and after unplugging a hub with a monitor, on each port.
(b) Windows-side build: mask PLL_UNLOCKED while the link is off, and find the leaked runtime reference on DP0.
(c) report to Yongxing Mou's thread. (d) add "any interrupt above 10,000/s" to the boot report and test kits.
A reboot should clear it (not tested). **Any CPU or battery measurement after 06:39:51 in this boot is spoiled.**

## 2. The slow llama.cpp CPU result (26 tokens/s) is probably this storm

- `docs/npu-first-work-2026-12-25.md` cites `npu-run-20261225T064242`, three minutes after the storm began.
- Three threads that wait for each other after every step (`barr`, two runs each): CPUs 7+8+9 17,829 steps/s, 7+8+1 about
  15,950, **7+8+0 642-675: 24 to 28 times slower.** One storm-hit core slows all the others. 12 threads always include CPU 0.
- Memory is not the limit: one P core reads 81 GB/s, one core of cluster 0 51 GB/s, three P cores 84 GB/s together.
- llama.cpp itself was not rerun (its folder belongs to the NPU session), so the cause is inferred.
- **The CPU side of the "NPU against CPU" table should be marked invalid and repeated** on a fresh boot, with
  6 threads on CPUs 6-11 and with 12. The NPU numbers may be affected too, as its CPU threads also share the machine.

## 3. CPU frequency: real clocks are 10-15 % below what Linux reports, and boost is off

| | CPUs 0-5 | CPUs 6-11 |
| --- | --- | --- |
| Range, normal | 355 MHz-3.418 GHz | 355 MHz-4.032 GHz |
| Boost steps | none | 4.454, 4.570, 4.723 GHz: **disabled** (`boost`=0, 0 time in state) |
| Requested under load (`scaling_cur_freq`) | 3.418 GHz | 4.032 GHz |
| **Measured** (`perf` cycles / time, one thread) | **3.06 GHz** | **3.43 GHz** |
| `cpuinfo_avg_freq` | 3.07 GHz | 3.44 GHz (agrees) |

- Load of 1, 6 and 12 threads (about 10 s in total): samples clustered at 3.07/3.44 GHz in every step, at 43-55 °C, with
  no Linux CPU cooling active. It looks like a fixed cap, not heat. A few samples read otherwise (3.1-4.3 GHz); not explained.
- Not usable: `cpuload`'s own "GHz" column (3.9-4.0). Its instruction chain is probably partly folded by the core.
- Inferred: a firmware limit on battery. Windows on battery also read 3.35 GHz and "90 %" (`docs/fan-thermal-windows-2026-09-27.md`).
  Linux was not told: `scaling_max_freq` is unchanged.
- Correction: "CPUs held 3.4 and 4.0 GHz, no throttling" (`docs/runbook-results-2026-10-21.md`, and `-16`'s results)
  most likely quotes the requested value, so it does not show the absence of a cap. Use `cpuinfo_avg_freq`.

**Governor:** `ondemand` on both policies, inherited from Ubuntu's 7.0.0-30 config, which the build script starts from
(`CONFIG_CPU_FREQ_DEFAULT_GOV_ONDEMAND=y`). Upstream's default for ARM64 is `schedutil`. The energy model is registered
(19 and 20 levels, capacities 553 and 1024) but energy-aware scheduling needs `schedutil`, so **it is not active**.
Cluster 0 made 120,000 frequency changes in 34 minutes and never used its 355 MHz step; cluster 1 spent most of its time there.
`power-profiles-daemon` has only a placeholder driver: GNOME's power modes should do nothing to the CPU.

Next: with a fresh boot, on AC and on battery, compare `cpuinfo_avg_freq` under a 10 s load; then an A/B of `schedutil`
against `ondemand` (idle power, one benchmark), and of `boost`=1 on AC. All three are runtime switches, no build needed.
If good, set `CONFIG_CPU_FREQ_DEFAULT_GOV_SCHEDUTIL=y` in the Windows-side build.

## 4. Battery life at idle

Three 10 s windows, desktop idle, brightness at maximum (2047), Wi-Fi in use, CPU 1-2 % busy, **storm active: not clean**:

| | W |
| --- | --- |
| battery driver | 8.5-9.7 (updates only every few seconds) |
| `sys` / `soc` | 8.8-9.4 / 1.8-2.4 |
| `wlan` (name not verified) | 3.8-4.8 |
| cluster 0 / cluster 1 | 0.80, constant / 0.33-0.89, falling as it got quieter |
| infra / dram / igpu | 0.6 / 0.3 / 0.1 |

Before the storm UPower logged 6.4-15.5 W in this boot, with other work running. `-31` measured 5-6.5 W.

What keeps it awake:
- **Memory-latency polling, known and still not applied.** `polling_interval` is 2 ms; `apss_cpucp_mbox` fires about
  2,100-2,600 times a second on CPU 0, all boot. CPU 0 slept only 17 s of 37 minutes, the other CPUs about 25-31 minutes. `-31`'s
  test found 0.5-1.5 W less at 1000 ms. Independent report on the driver's review thread (Anthony Ruhier, 2026-11-04,
  X1E laptop, screen off): 1.4 W against 0.9 W, and 20 ms was enough. qcom-next has no newer version (last 2026-11-03).
  **Cheapest measured gain:** a boot-time rule setting the interval of `ddr`, `ddr-qos` and `llcc` to 1000.
- The polled `ddr` reading stayed at 4761 MHz, the top step, in all 60 idle samples. The bandwidth requests that are always
  up: NVMe link 7.9 GB/s peak, three USB controllers 4.5 GB/s each. Whether the DDR really runs at the top is unknown (this
  reads the coprocessor's report), and the `qcom_stats` durations per DDR step are all 0.
- **USB never suspends:** all four controllers and their PHYs have `power/control=on`, active for the whole boot, also the
  two empty USB-C ports. Trying `auto` on them is a separate, supervised test (hotplug may break).
- The core, DDR and always-on sleep counters are 0: this boot had no suspend; normal idle does not reach them.

Already fine: the GPU idles at 310 MHz (GX domain off, 865 s suspended); video, camera, audio and I2C blocks suspend;
ADSP and CDSP sleep. Both PCIe links have L1, L1.1, L1.2 and clock power management on. NVMe's power-state limit is
100 ms, so APST is allowed; whether the drive uses it needs `nvme-cli`, not installed.

`pd_ignore_unused` seems to cost little: the domains without a runtime user that stay on are the UFS PHY's (crypto block)
and the two PDP ones. `clk_ignore_unused` leaves gates such as `gcc_usb3_mp_*`, `gcc_usb30_mp_*`, `gcc_sdcc2_apps_clk`
(202 MHz) and several QUP clocks on with no user. Gain unknown, probably small; a boot without the flag may hang.

## 5. Charger state (#15)

- Now, on battery, all supplies read 0, which is right. Not tested on the charger.
- In the older source the driver fills `ac`/`usb` `online` from the status reply's `charging_source` (1 AC, 2 USB, 3 wireless).
  The same reply has `power_state`, bit 0 "power online", **which the driver declares and never uses**. Inferred: HP's firmware
  leaves `charging_source` at another value on USB-C. Next: log both once on the charger (Windows-side build), then use bit 0.
- The multi-port patch (qcom-next `5906481cc4`, 2026-12-09) reads USB `online` with a separate USB request and adds
  `usb2`/`usb3` if the firmware reports more ports. Only `usb` exists here, so the firmware apparently reports one port,
  or the query fails. `online` was 0 while charging on `-28` and `-31` (older bases); `-34` on AC is unchecked.
- `87fd20da8c` (2026-10-17) announces changes of `online`; it cannot help while the value stays 0.
- `8f0b0feaa0` (2026-12-14) lets the device tree list the supplies that exist. Using it to drop `wls` (and `ac`) would
  remove UPower's "did not recognize type Wireless".
- The three UPower lines are from the **previous** boot (06:11:31-06:11:43), not this one. Inferred: UPower read the battery
  before the DSP had answered. `voltage_max_design` is 0 in this boot too, without the message.
- `charge_control_*_threshold` read 0/0 in the kernel while UPower shows 75/80: not the same source; which one is in force is unknown.

## 6. Current sensors, power limits, skin temperature (#16)

- `qcom_bcl_hwmon` is bound twice. `pmic@9`: 12.09 V, 0.575 A; alarms at 7.81/7.43/7.13 V and 7.01 A. `pmic@1`: alarm levels
  2.90/2.83/2.75 V, no reading. No alarm active; nothing reacts to them. The posted v5 is "changes requested" (2026-11-23).
- `qcom_spel`: only `sys` and `soc` have PL1-PL4, all 0 W / 0 s (= off); the other 14 zones only count energy.
  The driver is at v7 (2026-12-16, under review, tested by others on a ThinkPad T14s Gen 7 and a ZenBook A16).
- No upstream driver tying a thermal zone to a powercap limit was found. `power_allocator` and DTPM are built in, but steer
  cooling devices or CPU energy, not SPEL. SCMI powercap is only a module here, and no such zone appears.
- So Windows' budget (45 W to 20 W with skin temperature) needs a small userspace daemon: read `ec-therm2`, write SPEL PL1.
  First a supervised test that the firmware obeys one written limit. Low urgency: no thermal trouble was seen.

## 7. Thermal zones and fan

- 82 zones, all `step_wise`. At light load: CPU zones 42-46 °C; EC 41/43/44/37 °C; fan 2520 rpm.
- Throttling: `ec-therm1` 65 °C, `ec-therm3` 75 °C, `ec-therm4` 50 °C act on GPU and both CPU clusters; 14 GPU zones at 95 °C
  act on the GPU. **CPU zones have only a 115 °C critical trip**: below that Linux relies on the EC zones and the firmware.
  `ec-therm2` has no passive trip. The PMIC zones' 95 °C passive trips have no cooling device.
- The EC driver gives `fan1_input` only: no control, and no cooling device. The EC runs the fan.

## Next steps, by gain

1. Reboot before any further CPU or battery test; repeat llama.cpp on the CPU.
2. Fix the DisplayPort unplug storm (section 1): it costs one core and all cluster 0 idle until the next boot.
3. Set the memory-latency polling to 1000 ms permanently (0.5-1.5 W measured; no build).
4. AC against battery clock check, then boost on AC (up to 17 % above 4.03 GHz, if the firmware grants it; no build).
5. `schedutil` A/B, then the config line in the next Windows-side build.
6. Wi-Fi on/off power comparison (already proposed), after the reboot: `wlan` is the largest single reading.
7. Log `charging_source` and `power_state` on the charger; fix `online`.
8. Later: USB runtime suspend, a written SPEL limit, booting without `clk_ignore_unused`.
