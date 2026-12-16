# Kernel -28 results, December 16, 2026

`7.4.0-rc5-glymur-28` booted on the **test device tree** (model
`HP OmniBook 5 Laptop 16-bf1xxx (test)`), its second boot (the first, on
2026-12-15 at 23:15, ran 2 minutes). The runbook is
`docs/linux-runbook-28-2026-12-15.md`. Section A (the daily tree) still
needs its own boot. The owner reports that this kernel looks worse: no
battery in GNOME, and an external monitor that does not work. Unsanitized logs
are in `.work/k28-2026-12-16/`.

Setup on this boot:
- **For the first time, the boot stick sat behind a USB hub** on the left
  USB-C port (connector 0) instead of the right USB-A port. The firmware
  and GRUB booted from it there (`(hd2,gpt5)`).
- The hub (Super Top 4-port, USB 2.0 only, with an HDMI output) also
  carries a microSD reader and the Dell receiver. The monitor is on the
  hub's HDMI.
- The charger was on the right USB-C port (connector 1) and a headset was
  in the combo jack.

| Step | Result |
| --- | --- |
| A0 clock | **fail**: `no ACPI bridge time (-5), using the RTC service`, then the RTC service's `0x68 failed (-110)` as before. `glymur-rtc-hctosys@rtc0` gave up after 30 s; `timedatectl` gets `Failed to read RTC: Input/output error` |
| **Battery** | **regression**: `qcom-battmgr-bat` reads capacity, energy, power, cycles and status, but `present` is **0**. UPower marks the battery not present and GNOME shows none (below) |
| A1 lifted blocks | pass: `pstore_disable` N, backend `efi_pstore`; fwupd `static` and its timer `enabled`; no `grub-install` diversion. grub and shim are no longer held; `apt-mark showhold` lists `flash-kernel`, `linux-generic`, `linux-headers-generic` and `linux-image-generic`, holds the installer does not touch |
| **B1 SCMI, `scmi-cpufreq` built in** | **fail**: four timeouts on instance 0's performance protocol, `scmi-cpufreq` fails with -110, no cpufreq policy. `check-scmi-raw.sh` (fixed, below) shows why |
| B2 headset | `-27`'s newer jack detection, first run: **jack detection, the button and the alert storm unchanged from `-26`**; playback works, with the per-stream left/right swap; the microphone picks up taps through heavy noise (below) |
| USB-C hub | works: the hub enumerates at high speed on `a600000.usb` (connector 0, the laptop sources VBUS); the stick, the card reader and the receiver (full speed, behind the hub) all work |
| Charging | works on connector 1: the UCSI supply is online with PD and the battery charges at about 48 W. `qcom-battmgr-ac` and `qcom-battmgr-usb` read `online=0` while charging |
| External monitor (HDMI on the hub) | expected to fail on this tree, which has DisplayPort off. **On the A/V tree it works** (section C) |

## B2. Headset

`headset-test-20261216T225326.txt` (two earlier starts were cut short).
The headset is a combo with one button. It was in the jack from boot, and
the storm began at 4.2 s, just after the codec probed, with no failed
transfer before it. Unplugged at the end, the storm went on at about 58 a
second. As on `-26`, once it starts it lasts until reboot.

- **Jack detection:** still fails. `GE 35 Detected Mode` reads **3**
  (`-23`: 0) whether the headset is in or out. Writing `GE 35 Selected
  Mode` fails with `Device or resource busy`, and `Headphone Jack` and
  `Mic Jack` stay `off`. The newer PENDING code changes the value read,
  not the outcome. The failing alert reads (`MAX_RETRY`) are still the
  likely reason no detection event arrives.
- **Playback:** the first left and right tones came out on the right
  sides. In the volume test the −40 dB "left" tone came out on the right,
  and the owner found the first tone already loud. In the six-stream test
  four of six left tones came out on the right. The codec registers were
  identical for every stream, so the swap is before SoundWire (codec DMA
  or RX macro), unchanged from `-26`. Snapshots are in
  `.work/k28-2026-12-16/headset-swap-20261216T225410/`.
- **Microphone:** `SWR_MIC0` again, at full scale (peak 32767). Played
  back, it was heavy white noise with the taps audible, so the microphone
  records but far too hot or unbiased. The kernel says `supply
  vdd-mic-bias not found, using dummy regulator`. The other eleven inputs
  fail with `-EIO`, as before.
- **Button:** play/pause pressed, no event.
- **Underflows** during the test on both buses (`6c80000` speakers,
  `7630000` headset: `trf on Slave 1 failed:-5`), as on `-26`.

## C. External display on the A/V tree: works

A third boot, on "Ubuntu on SSD: A/V test device tree" (model
`(test, A/V)`), at 23:03. The monitor stayed on the hub's HDMI output, and
the hub went into each USB-C port in turn, with `check-display.sh` after
each (`display-test-20261216T230326.txt`, `…230355.txt`):

| Port | DRM connector | State | Modes (first three) | GNOME |
| --- | --- | --- | --- | --- |
| left, connector 0 (`mdss_dp0`) | `DP-1` | connected, enabled | 1600x900, 1440x900, 1440x900 | lists `DP-1`, monitor `HMCD500346`, beside `eDP-1` |
| right, connector 1 (`mdss_dp1`) | `DP-2` | connected, enabled | the same | lists `DP-2`, the same monitor |

This is the first time an external display has worked on this laptop
under Linux. The EDID read over AUX works on both ports, and each port's
DisplayPort mode (`ff01`) is active. The kernel log has no DisplayPort,
AUX or link-training error and no warning, and the laptop did not hang
(October's `-15` test tree failed the EDID read and then hung). As
expected, UCSI still lists no partner alternate mode for the hub: the DP
state comes through `pmic_glink_altmode`. **Hot-unplug and replug** with the desktop extended (23:18:00, back at
23:18:08): the owner found both fine. The hub and its devices disconnected
and re-enumerated cleanly, the monitor came back as `DP-1`, and the
kernel logged no DisplayPort error. The amplifiers logged parity errors
during the replug, but stayed `UNATTACHED`. Not yet: DisplayPort audio
(no sound-card route yet).

**Refresh rate.** The monitor is a Samsung S20C300 (EDID 1.3). Its only
1600x900 timing is 60 Hz (108 MHz). Its range limits allow 56–75 Hz, but it
lists 75 Hz only at 1440x900, 1152x864, 1024x768 and below, and its EDID
does not allow GTF-derived modes (feature bit 0 clear). GNOME offers
exactly these modes, so 1600x900 at 75 Hz is the monitor's limit, not
Linux's. Switched to 1440x900 at 74.98 Hz through Mutter, the CRTC ran
`"1440x900": 75 136750`, and `dp_debug` reported the link as 2 lanes at
5.4 Gb/s (HBR2), 24 bpp, refresh 75, with no kernel error.

**The rest of the A/V boot:**
- **GPU** with the monitor attached: `check-mesa.sh` glmark2 15435 at
  1.7 GHz, vkcube 1000 frames, no kernel error
  (`mesa-test-20261216T230745.txt`).
- **`check-dt-audit.sh`** (`dt-audit-20261216T230903.txt`, prompts not
  answered): the rails as on `-27` (`vreg_l2f0` 936000 µV; `vreg_l1b0`
  disabled with no users, also as on `-27`); glmark2 13716; SCMI timeouts
  and no cpufreq policy (this tree inherits the test tree's SCMI). **USB-C
  idle reached for the first time on one port**: with the hub on the right
  port, `a600000.usb` (left, empty) runtime-suspended. The 1 GiB NVMe read
  passed and the panel stayed connected, with no error while idle.
- **CPUCP mailbox storm** on this tree too. The interrupt numbers moved
  (GIC hwirq 60 is IRQ 171 here): 750,000 in about 6 minutes.
- **Audio:** WirePlumber again started before the session's device ACLs
  and offered only "Dummy Output" until `systemctl --user restart
  wireplumber`. The internal microphones then recorded room noise (RMS
  about 71 on both channels). **The speakers failed on this boot.** At
  22.5 s the speaker bus (`6c80000`) logged an unknown interrupt (2048) and
  write-FIFO overflows, and `wsa884x` failed `pm_runtime_get` with -61.
  Both amplifiers stayed `UNATTACHED`, and test tones played into
  nothing, each with an `SWR bus clsh`. On the test-tree boot an hour
  earlier they were attached.

The battery reads `present=0` on this tree too (77 %, discharging), so
the battery regression does not depend on the device tree. With nothing in
the jack at boot, the headset storm did not start (0 lines).

## The battery

`/sys/class/power_supply/qcom-battmgr-bat/present` is 0 on this boot,
before and after reloading `qcom_battmgr`. All other properties are live
(37 % discharging at 6.8 W, then charging at 48 W). The ADSP's battery
manager answers `BATT_PRESENT` with 0.

UPower's history shows the change. On `-27`'s test tree (2026-12-15,
15:01) it logged the battery under its serial (`history-charge-GD03059XL-…`,
91 %, discharging). On `-28` it files the supply under `generic_id`, as
`unknown` at 0 %.

`qcom_battmgr.c`, `pmic_glink.c`, `pmic_glink_altmode.c`, `ucsi_glink.c`
and `rtc-qcom-glink.c` are byte-identical in `-27`'s base (`65efa5be073d`)
and `-28`'s (`0abb9e44ed4a`). The only new PMIC GLink traffic in `-28` is
`glymur-bringup/0007`: a read under owner `0x800e`, the ADSP's ACPI bridge.
Windows also reads the battery (`_BST`, `_PSR`) through that bridge. The ADSP answered it
with something other than the time (`-5`: a reply with the wrong address or
length). The leading hypothesis is that this first bridge request switches
the ADSP's battery manager to its ACPI-bridge mode, where the GLink
`BATT_PRESENT` property reads 0. The other `-28` change on this path is
`allow-set-time` in the device tree, which only permits writes. Since the bridge read failed, any write
(the kernel's NTP sync) took the old RTC-service path, not the bridge.

`rtc_qcom_glink` cannot be unloaded on a running system (it is held, most
likely by the alarm timer), so the test needs a boot with the module
blocked:
1. Block `rtc_qcom_glink` for one boot; check `present` (expect 1).
2. Then `modprobe rtc_qcom_glink dyndbg=+p` and read the clock once: the
   debug lines give the bridge reply's opcode and length, and `present`
   shows whether it drops to 0 at that moment.

If it drops, `0007` must not send the bridge request until the reply is
understood, and the clock stays broken until then.

## B1. SCMI: the firmware does not ring for the performance protocol

`check-scmi-raw.sh` tested the debugfs message files without `sudo`, so its
first run sent nothing. The check now runs under `sudo`. Second run,
`scmi-raw-20261216T222955.txt`:

| Instance | Command | With the interrupt | Polled |
| --- | --- | --- | --- |
| 0 (`Qualcomm:PDP0`, `pdp0_mbox`) | base `PROTOCOL_VERSION` | reply in 0.0 ms, IRQ 167 +1 | reply |
| 0 | perf `PROTOCOL_VERSION` | **no reply within 1000 ms**, IRQ 167 +0 | reply in 0.1 ms (status -4) |
| 0 | perf `PROTOCOL_ATTRIBUTES` | **no reply within 1000 ms**, IRQ 167 +0 | reply in 0.0 ms, status 0 |
| 1 (`cpucp_mbox`) | base and perf | replies | replies |

Both protocols share instance 0's one `tx` channel (`pdp0_mbox 0`, the
same shared memory). The CPUCP writes the performance reply at once, but
raises the doorbell only for the base protocol. Pinning the interrupt to
CPU 0 changes nothing. So this is not the CPUCP mailbox's register access
(`74f1cf02d9`) and not module load order (`-28` builds the drivers in). The
firmware does not signal performance-protocol completions, and
`arm,no-completion-irq` stays in the daily tree and the upstream DTS. The
test tree should get it back in `-29`.

Also seen: the second CPUCP mailbox's interrupt (`mailbox@17620000`,
IRQ 168, SCMI instance 1) fires about **3000 times a second**
continuously, all on CPU 0 (1.39 million by 8 minutes). The handler
acknowledges only channels 0–2 (`num_chans = 3` for the X1E80100 data
Glymur uses). Whether a channel above 2 is signalling, and whether the
daily tree shows the same rate, is open. The boot report should record
this count from `-29` on.

## Next boot

The daily tree ("Ubuntu on SSD") with `rtc_qcom_glink` blocked through
`/etc/modprobe.d`, so one boot gives section A and the battery test above.
Afterwards: remove the block. B3 (suspend) and D (the pstore crash) were
not run on the test-tree boot, which shut down normally.
