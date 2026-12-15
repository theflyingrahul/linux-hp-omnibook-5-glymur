# Kernel -27 results, December 15, 2026

`7.4.0-rc5-glymur-27` (qcom-next on Linux 7.4-rc5) was installed from the
USB stick and booted once so far, on the **test device tree** (model
`HP OmniBook 5 Laptop 16-bf1xxx (test)`). The tests follow
`docs/linux-runbook-27-2026-12-15.md`, section B first; section A (the daily
tree) needs the next boot. No audio test was run on this boot (B4 skipped,
and A1's speaker and microphone check is left for the daily boot). Raw logs,
sanitized, are in `captures/2026-12-15-k27/`; unsanitized copies are in
`.work/k27-2026-12-15/`. The RTC still does not work, so this boot's report
carries the pre-NTP name `boot-20261002T230655-f32c3291.txt`.

| Step | Result |
| --- | --- |
| A1 basics on 7.4-rc5 (on the test tree) | pass for the kernel log: no UBSAN, unbalanced, oops, BUG or WARNING; no deferred probe; no failed unit. The PMH0110 temperature alarm binds now. Audio not checked |
| A2 DT audit (on the test tree) | pass: all rails kept on are enabled, `vreg_l2f0` at 936000 µV, NVMe read OK, no NVMe, PCIe or eDP lines. The USB-C controllers did not runtime-suspend in the 60 s, so the idle case the rail fix targets was not reached |
| **B1 GPU at 1.7 GHz** | **pass**: 1.55 and 1.7 GHz offered, 1.85 GHz not; the GPU held 1.7 GHz under glmark2, which scored 15548 and 15121 (`-26`: 14338 at 1.35 GHz). No GPU fault, hang or recovery, no corruption, the deck normal |
| **B2 SCMI without the workaround** | **fail**: instance 0 times out on the performance protocol and **no cpufreq policy exists**. The workaround stays |
| **B3 USB-A with HP's values** | **pass**: both overrides applied and read back; 20 of 20 cycles back at SuperSpeed, no link errors |
| B4 headset | not run (audio) |
| B5 suspend | not run: the laptop was on battery, and the step wants the charger in |
| C A/V tree | not run |
| A3 EC events (on the test tree) | pass: no failed event read or clear, and every key worked at the end. The owner pressed F5 (also held), F6, F9, brightness and Left Shift+Fn |
| A4 power key (on the test tree) | the key reaches Linux (`Power key pressed short`) and GNOME opened its power dialog; one press logged for two made (below) |
| A5 USB-C, A6 charging | not run: no USB device or charger at hand |

## B1. GPU at 1.7 GHz

- `devfreq` for `3d00000.gpu`: available `310000000` … `1350000000
  1550000000 1700000000`, `max_freq` 1700000000. 1850000000 is absent, as
  speed bin 2 requires.
- `check-mesa.sh` (`mesa-test-20261215T150701.txt`): glmark2 (GLES 2,
  Wayland, 1280x800 windowed) **15548**, about 8 % above `-26`'s 14338 at
  the 1.35 GHz cap, on the same five scenes. The sampled clock was 1.7 GHz
  in 98 of 100 samples. `vkcube` ran 1000 frames on the X2-85.
- `check-dt-audit.sh`'s off-screen glmark2 run scored 13442 and also peaked
  at 1700000000. Off-screen and windowed scores are not comparable.
- No `adreno|gmu|hang|fault|recover` lines after either run.
- The owner watched a second windowed run (`mesa-test-20261215T152334.txt`):
  glmark2 **15121**, 1.7 GHz in 98 of 100 samples, `vkcube` 1000 frames,
  no GPU lines in the kernel log. The owner saw no corruption, and the
  keyboard deck felt normal. About
  two minutes later the EC's thermistors read 42/44/40/33 °C with the fan
  stopped (0 rpm); after the audit's off-screen run they had read
  42/44/43/33 °C at 2566 rpm.
- As glmark2 started, the speaker bus logged two WSA884x `Parity error
  detected` lines, and 42 s later a `SWR bus clsh detected`
  (`journal-kernel-soundwire-glmark2.txt`). Both were seen on `-26` too; no
  sound was playing.

B1 passes in full: no corruption, a normal deck, no faults. By the
runbook, the 1.35 GHz cap leaves the daily tree and the upstream form.

## B2. SCMI without `arm,no-completion-irq`

`arm,no-completion-irq: absent`, and:

    [ 7.616184] arm-scmi arm-scmi.0.auto: timed out in resp(caller: do_xfer+0x158/0x780)
    [ 7.616395] arm-scmi arm-scmi.0.auto: Failed to query supported version for protocol 0x13.
    [ 7.647777] scmi-perf-domain scmi_dev.3: probe with driver scmi-perf-domain failed with error -110
    [ 7.710426] scmi-cpufreq scmi_dev.4: probe with driver scmi-cpufreq failed with error -110

Four timeouts in total, all on instance 0, all for the performance protocol
(0x13). `/sys/devices/system/cpu/cpufreq/` is empty: no policy, so the CPUs
stay at the firmware's clocks. The base protocol on the same instance did
answer at 1.14 s (`SCMI Protocol v2.0 'Qualcomm:PDP0'`), so completions
are not lost on every message.

The two instances use different CPUCP mailboxes. Both are bound to
`qcom_cpucp_mbox`:

| Instance | Mailbox | Shared memory | Result |
| --- | --- | --- | --- |
| `/firmware/scmi` (0, `Qualcomm:PDP0`) | `mailbox@17610000`, channels 0 and 1 | `sram@81e08600/scp-sram-section@180` | perf protocol times out |
| `/firmware/scmi-1` (1, vendor protocol 0x80) | `mailbox@17620000`, channels 0 and 2 | `sram@18b4e000/scp-sram-section@0` | binds |

So the CPUCP mailbox `readq()` fix (`74f1cf02d9`) is not enough for
instance 0. Per the audit doc, the property stays in the daily tree and the
upstream form. The test tree should get it back in the next kernel, since
without it this tree has no CPU frequency scaling. The log is
`journal-kernel-scmi-test-tree.txt`.

## B3. USB-A with HP's PHY values

`usb-test-20261215T151709.txt`:

    HP PHYC overrides in this device tree: 00000158 000000a0 00000178 00000090
    qcom-qmp-combo-phy 88e1000.phy: USB3 lane A 0x158 = 0xa0 (read back 0xa0a0a0a0)
    qcom-qmp-combo-phy 88e1000.phy: USB3 lane A 0x178 = 0x90 (read back 0x90909090)

The 1 GiB read ran at 127 MB/s. All 20 cycles (alternating device reset,
and SuperSpeed port off/on followed by a high-speed reset) came back at
SuperSpeed 5000, with no link errors during the boot or the test. A5 on
the daily tree repeats this with Linux's values.

The stick's four mounted partitions were unmounted with `udisksctl` first,
because the test stops on mounted partitions and was run without a
terminal.

## A3 and A4 on the test tree

The test tree includes the daily tree, so the EC and PMK8850 nodes are the
same as on the daily entry.

- **A3:** after F5 (pressed, then held 3 s), F6, F9, F3/F4 and Left
  Shift+Fn, each a few times quickly, `cannot (read|clear) EC event`
  printed nothing, and the owner found every key still working.
- **A4:** the owner pressed the power key once briefly, then held it 1–2 s.
  logind logged one press, at 15:26:28 (`Power key pressed short.`), and
  gnome-shell opened its end-session dialog at the same second
  (`journal-power-key.txt`). The PMK8850 key reaches Linux as
  `pmic_pwrkey`. Only one of the two presses was logged; which one is
  open.

## A1 and A2 on the test tree

- `UBSAN|Unbalanced|Oops|BUG:|WARNING:`: nothing.
- **The PMH0110 temperature alarm is fixed.** `qcom-spmi-adc5-gen3` binds
  (`iio:device0`, `spmi-adc5-gen3`). `pmic@7:temp-alarm@a00` is bound, and
  `pmh0110-f0-thermal` and `pmh0110-h0-thermal` read 37 °C. One `ERROR: could
  not get IIO channel …pmic@7/temp-alarm@a00:thermal(0)` at 7.68 s is the
  deferral before the ADC probed. The boot report's deferred-probe section
  is empty.
- The rest of the warnings match `-26`: the pre-rootfs `gen80100_sqe.fw`
  attempts, the RTC's `0x68 failed (-110)` retries, the FastRPC DMA-range
  warning, and `pmic_glink` device-link warnings.
- `check-dt-audit.sh` (`dt-audit-20261215T151018.txt`): every rail
  `docs/dt-audit-2026-12-15.md` keeps on is `enabled`. These are L1_C,
  L1_F, L2_F_E0, L2_F_E1, L3_F, L4_C, L4_F, L4_H, L7_B, L15_B and L18_B.
  `vreg_l2f0` is at 936000 µV. Nothing was plugged into USB-C, but after
  60 s both `a600000.usb` and `a800000.usb` were still `runtime=active`.
  So the PHYs stayed powered, and the NVMe read (OK) and the panel (still
  `connected`/`enabled`) did not test the case the rail fix is for. The
  owner has not yet confirmed the picture during that step.

**Tool fix:** `check-dt-audit.sh` looked only for a `glmark2` binary. This
laptop has only `glmark2-es2-wayland`, so the script would have skipped its
GPU step. It now takes the first of `glmark2`, `glmark2-es2-wayland` and
`glmark2-wayland`.

## Still to run

- On the daily entry ("Ubuntu on SSD"): A1 (with the speakers and
  microphones, when sound is allowed), A2 (expect 1350000000 and
  `arm,no-completion-irq: set`) and the USB-A stress with Linux's values.
- With the accessories: A5 on both USB-C ports (the Dell receiver straight
  into each port) and A6 charging.
- B4 headset, B5 suspend with the charger in, and section C.
