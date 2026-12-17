# Kernel -31 results, and the linux-next test, December 17, 2026

`install-from-usb.sh` ran on `-30` (test tree, boot at about 13:29) and
installed `7.4.0-rc5-glymur-31` and the linux-next test kernel
`7.4.0-rc7-next-20261216-glymur-n1`. The runbooks are
`docs/linux-runbook-31-2026-12-17.md` and
`docs/linux-runbook-next-2026-12-17.md`. Unsanitized logs are in
`.work/k31-2026-12-17/`. The boot stick was in the right USB-A port
throughout.

| Boot | Kernel, tree | What happened |
| --- | --- | --- |
| 13:27 (`9af790ad`) | `-30`, test tree | the boot stick failed at SuperSpeed (below); the owner rebooted |
| about 13:33 | linux-next, upstream DTB | **black screen after GRUB, no journal, no pstore** (below) |
| 13:37 (`39ddb28f`) | **`-31`, daily tree** | the runbook's A steps; first daily-tree boot since `-27` |
| 14:25 (`c1affbbb`) | `-31`, daily tree | after an unrelated reboot by the owner: A4 USB |

## `-31` on the daily tree

| Step | Result |
| --- | --- |
| **A0 battery** | **pass.** `present=1`. UPower shows GD03059XL at 84%, 98.4% capacity, 95 cycles; GNOME shows the battery. State follows the charger: charging at 30–43 W, discharging when unplugged, charging again on either USB-C port. (The runbook's `grep -i bat` picks `line_power_qcom_battmgr_ac` first; use `battery_qcom_battmgr_bat`) |
| A0 clock | **pass.** `rtc0` = `rtc-pm8xxx`, `hctosys=1`; `rtc0 - system` = 1 s, 12 h after `-30`'s `--set`. chrony had synchronised before the first command, so no "date before NTP" |
| A1 logs | **pass.** No UBSAN, Unbalanced, Oops, BUG or WARNING lines; cpufreq `policy0` and `policy6`; nothing in `devices_deferred` |
| A1 GPU | **pass.** GL, GLES, GLX and Vulkan on the Adreno X2-85 (Mesa 26.3 from `/opt/mesa-glymur`); glmark2 14958, GPU at 1.7 GHz under load |
| **A1 speakers** | **pass on the first boot**: 440 Hz tones on both, left only, right only, each on the right side (PipeWire at 50%; the kernel cap holds). Both amplifiers logged a parity error at 401 s, during glmark2, before the test; the tones played after it. **Second boot: amplifiers `UNATTACHED`** after a bus fault (below) |
| **A2 memory-latency polling** | **a saving in every cycle** (`memlat-power-20261217T134622.txt`; battery, idle desktop, backlight 2047, GNOME blanking off for the run): default 6.50 / 6.50 / 5.60 W, 1000 ms 5.03 / 5.44 / 5.14 W, so −1.47, −1.06, −0.46 W. Interrupts 2,555–2,694 a second against 8. The power fell through the run, so the true saving is nearer the last cycle's 0.5 W than the first's 1.5 W |
| **A3 external monitor** | **pass on both ports.** Right port (hub's HDMI): `DP-2`, 1600×900, lit, desktop extended, the hub's stick works. Left port: `DP-1`, lit, extended, unplug and replug work (`display-test-20261217T141422.txt`, `-141553.txt`) |
| **A4 USB-C** | **pass.** The Dell receiver straight into each port at full speed; the USB-C stick in each port at SuperSpeed (5000M), six attaches without error (`usb-1.txt` to `usb-3.txt`) |
| **A4 USB-A stress** | **pass, 20 of 20** (`usb-test-20261217T143244.txt`): back at SuperSpeed every cycle, 0 link errors, 1 GiB read at 131 MB/s. The daily tree carries HP's PHY values since `-29` (`0x158 = 0xa0`, `0x178 = 0x90`, read back). The test-tree boot's failure at 13:27 below was on the same values |
| **A4 charging** | **pass.** PD charging from either USB-C port (`ucsi.01`, `ucsi.02`). `qcom-battmgr-ac`/`-usb` still read `online=0` while charging. **The charge limit:** GNOME's "Maximise charge" stops charging instead of removing the limit; `docs/charge-limit-2026-12-17.md` |
| **A4 power key** | **short taps are lost before Linux.** Presses of 0.57–0.73 s and a 2 s hold were each logged as one press and one release (the hold as 1.99 s), and GNOME's dialog followed each. Quick taps raised nothing: three taps left the `pmic_pwrkey` interrupt count at 8, the four logged pairs. The driver's software debounce is 1.95 ms (PON PBS `DBC_CTL` 0x871 = 0x05), so the filtering is upstream of the PMIC's power-key status, probably in HP's power-button path. `-27`'s "one press logged for two" fits this |
| B suspend, pstore, Iris | not run |

### Speakers lost on the second boot

On the 14:25 boot, after the hub, charger, receiver and USB-C stick were
moved around the USB-C ports, the WSA SoundWire master (`6c80000`) logged:

| Time | SoundWire | USB-C, nearest |
| --- | --- | --- |
| 86.7 s | `SWR bus clsh detected` | hub unplugged at 84.7 s |
| 197.8 s | `SWR bus clsh detected` | USB-C stick unplugged at 197.7 s |
| 218.9 s | `SWR unknown interrupt value: 2048`, then five `write overflow` | USB-C stick attached at 217.1 s |

GNOME's next sound then failed with `pm_runtime_get` −61 on `wsa884x`, and
both amplifiers read `UNATTACHED` for the rest of the boot, as on `-15`
(`docs/audio-speakers-down-2026-10-21.md`) and `-28`'s A/V boot. On the
first boot the one clash (65.3 s) came 2.5 s before the hub enumerated.
Not every USB-C event matched: the receiver's attaches and detaches did not.

A controlled test afterwards (`swr-usbc-plugtest.txt`), seven plug or
unplug events of the stick in each port and a receiver move, logged no
SoundWire event, but the amplifiers were already off the bus, and a clash
needs a second device driving it. So USB-C plugging is a lead for the
clashes, not a finding. Next: the same plug test on a fresh boot with the
amplifiers attached, watching `status` of both `sdw:1:0:0217:0204:00:*`.

### Other

- The boot stick failed on the `-30` test-tree boot at 13:27: it enumerated
  at SuperSpeed, then `Device not responding to setup address` and
  `device not accepting address N, error -71` on repeated resets for the
  whole 58 s (27 resets), with the stick seen and lost several times. The
  owner rebooted. The first such failure since `-29`'s 20 of 20; the
  attach worked on every other boot since `-26`.
- The hub's stick read with errors at boot on the second `-31` boot
  (`DID_ERROR`, reads at sectors 1200 and 249736232), then re-enumerated
  2 s later and worked.
- GNOME Settings' charge thresholds read 75/80 in UPower while the driver
  read 0/0 at boot: UPower shows its configured values, not the firmware's.

## linux-next (`7.4.0-rc7-next-20261216-glymur-n1`)

**Black screen after GRUB.** No journal entry, nothing in pstore or
`/var/lib/systemd/pstore`. So it stopped before journald, or at least
before the root file system was writable.

Why nothing showed: the configuration has no early framebuffer.
`build-next-glymur.sh` starts from `-31`'s `.config`, where
`CONFIG_SYSFB_SIMPLEFB=y` drives `simpledrm`. linux-next no longer has that
option (olddefconfig dropped it), and neither `CONFIG_DRM_EFIDRM` nor
`CONFIG_FB_EFI` is set, so nothing binds the firmware framebuffer and the
console has no output until `msm` loads from the root file system. The
runbook's "this entry shows the boot messages" could not hold.

Where it stopped is not known. The built-in boot path matches `-31`
(`NVME_CORE`, `BLK_DEV_NVME`, `EXT4_FS`, `PCIE_QCOM`, `PHY_QCOM_QMP_PCIE`,
the Glymur GCC, TCSR, pinctrl and interconnect, `QCOM_SCM`, `ARM_SCMI_*`
all `=y`). Against the daily tree, linux-next's own DTB:
- enables `qcom,glymur-av1ecc` (module, not loaded before root);
- has no `/chosen` (the EFI stub creates it), and leaves disabled or out the Bluetooth UART, the memlat
  SCMI channel (`scmi-1`, `mailbox@17620000`), `power-limits@ef3b000`, the
  PMK8850 ADC and two temperature sensors, `crypto@1d88000` and the UFS ICE
  link;
- drops `t-power-on-us` from the four PCIe ports and the refgen supplies
  from three PCIe PHYs;
- reserves more TLMM pins (56–59 and 116, the Bluetooth UART and enable);
- changes the `usb@a200000` (camera controller) clock to 200 MHz at
  `opp-256`, and the DWC3 interrupt lists.
None of these obviously stops the kernel before root.

**Next:** rebuild as `-n2` with `CONFIG_DRM_EFIDRM=y` (and
`CONFIG_DRM_SIMPLEDRM=y` kept), so the next attempt shows where it stops;
`build-next-glymur.sh` should require it. Then photograph the last screen.
