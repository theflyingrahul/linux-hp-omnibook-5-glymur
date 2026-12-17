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
| 14:40 (`a65d9618`) | `-31`, test tree | `docs/linux-runbook-31-test-2026-12-17.md` steps 1 to 3; ended by the pstore crash test |
| 14:52 (`b0e79b8a`) | `-31`, daily tree | step 4, suspend; froze in the battery drain cycle |
| 15:19 (`bc19ceb9`) | `-31`, daily tree | after the forced power-off |

## `-31` on the daily tree

| Step | Result |
| --- | --- |
| **A0 battery** | **pass.** `present=1`. UPower shows GD03059XL at 84%, 98.4% capacity, 95 cycles; GNOME shows the battery. State follows the charger: charging at 30–43 W, discharging when unplugged, charging again on either USB-C port. (The runbook's `grep -i bat` picks `line_power_qcom_battmgr_ac` first; use `battery_qcom_battmgr_bat`) |
| A0 clock | **pass.** `rtc0` = `rtc-pm8xxx`, `hctosys=1`; `rtc0 - system` = 1 s, 12 h after `-30`'s `--set`. chrony had synchronised before the first command, so no "date before NTP" |
| A1 logs | **pass.** No UBSAN, Unbalanced, Oops, BUG or WARNING lines; cpufreq `policy0` and `policy6`; nothing in `devices_deferred` |
| A1 GPU | **pass.** GL, GLES, GLX and Vulkan on the Adreno X2-85 (Mesa 26.3 from `/opt/mesa-glymur`); glmark2 14958, GPU at 1.7 GHz under load |
| **A1 speakers** | **pass on the first boot**: 440 Hz tones on both, left only, right only, each on the right side (PipeWire at 50%; the kernel cap holds). Both amplifiers logged a parity error at 401 s, during glmark2, before the test; the tones played after it. **Later boots: the amplifiers dropped off the bus** after bus clashes that follow the audio stack opening the speakers (below) |
| **A2 memory-latency polling** | **a saving in every cycle** (`memlat-power-20261217T134622.txt`; battery, idle desktop, backlight 2047, GNOME blanking off for the run): default 6.50 / 6.50 / 5.60 W, 1000 ms 5.03 / 5.44 / 5.14 W, so −1.47, −1.06, −0.46 W. Interrupts 2,555–2,694 a second against 8. The power fell through the run, so the true saving is nearer the last cycle's 0.5 W than the first's 1.5 W |
| **A3 external monitor** | **pass on both ports.** Right port (hub's HDMI): `DP-2`, 1600×900, lit, desktop extended, the hub's stick works. Left port: `DP-1`, lit, extended, unplug and replug work (`display-test-20261217T141422.txt`, `-141553.txt`) |
| **A4 USB-C** | **pass.** The Dell receiver straight into each port at full speed; the USB-C stick in each port at SuperSpeed (5000M), six attaches without error (`usb-1.txt` to `usb-3.txt`) |
| **A4 USB-A stress** | **pass, 20 of 20** (`usb-test-20261217T143244.txt`): back at SuperSpeed every cycle, 0 link errors, 1 GiB read at 131 MB/s. The daily tree carries HP's PHY values since `-29` (`0x158 = 0xa0`, `0x178 = 0x90`, read back). The test-tree boot's failure at 13:27 below was on the same values |
| **A4 charging** | **pass.** PD charging from either USB-C port (`ucsi.01`, `ucsi.02`). `qcom-battmgr-ac`/`-usb` still read `online=0` while charging. **The charge limit:** GNOME's "Maximise charge" stops charging instead of removing the limit; `docs/charge-limit-2026-12-17.md` |
| **A4 power key** | **short taps are lost before Linux.** Presses of 0.57–0.73 s and a 2 s hold were each logged as one press and one release (the hold as 1.99 s), and GNOME's dialog followed each. Quick taps raised nothing: three taps left the `pmic_pwrkey` interrupt count at 8, the four logged pairs. The driver's software debounce is 1.95 ms (PON PBS `DBC_CTL` 0x871 = 0x05), so the filtering is upstream of the PMIC's power-key status, probably in HP's power-button path. `-27`'s "one press logged for two" fits this |
| B | on the test tree and the following boots, below |

### Speaker clashes: they follow the audio stack, not USB-C

The WSA SoundWire master (`6c80000`) logged clashes (`SWR bus clsh
detected`) on most boots today. After one, both amplifiers can drop off the
bus (`UNATTACHED`) and stay off: the next playback fails with
`pm_runtime_get` −61 on `wsa884x`, or plays nothing, as on `-15`
(`docs/audio-speakers-down-2026-10-21.md`) and `-28`'s A/V boot.

At first the clashes on the 14:25 boot looked tied to USB-C plugging:

| Time | SoundWire | Nearest event |
| --- | --- | --- |
| 86.7 s | clash | hub unplugged at 84.7 s |
| 197.8 s | clash | USB-C stick unplugged at 197.7 s |
| 218.9 s | `SWR unknown interrupt value: 2048`, five `write overflow`, then PipeWire's `playback open failed: No data available` | USB-C stick attached at 217.1 s |

But GNOME plays its `device-added` and `device-removed` event sounds on a
USB plug (`event-sounds` is on), so each plug also opened the speakers.
The other boots show the same pattern with no USB-C event at all:

| Boot | Clash | Just before |
| --- | --- | --- |
| 13:37, daily | 65.3 s | login |
| 14:40, test | 15.169 s | the session's `sound.target` at 15.163 s (WirePlumber takes the card) |
| 14:40, test | 96.9 s | the first test tone |
| 14:52, daily | 18.928 s | the session's `sound.target` at 18.678 s |
| 14:52, daily | 264.974 s | a text-console login at 264.96 s (the desktop session goes inactive, WirePlumber reconfigures) |
| 14:52, daily | 274.248 s | back to the desktop (WirePlumber's endpoints re-registered at 273.99 s) |

So a clash comes when PipeWire or WirePlumber opens, closes or reconfigures
the speaker path, not from USB-C. Not every such moment clashes (none at
the 15:19 boot's login; the amplifiers are attached there). The controlled
plug test on the 14:25 boot (`swr-usbc-plugtest.txt`), with the amplifiers
already off the bus, logged nothing, which fits: with no amplifier to open,
nothing clashes. The Iris firmware banner 1.4 ms before the 15.169 s clash
is a coincidence of timing. Next: reproduce on demand with the amplifiers
attached, by opening and closing the speaker PCM (`aplay` of silence, then
a WirePlumber profile switch) and logging each step and the amplifiers'
`status`.

The cursor jump the owner reported at about 14:44:50 on the test tree did
not line up with a clash. A 60 s recording of the touchscreen, the
touchpad and its "Mouse" node right after (the owner using the touchpad)
showed no touchscreen contact, no "Mouse" motion and no touchpad step over
15 mm.

## The test tree (`docs/linux-runbook-31-test-2026-12-17.md`)

| Step | Result |
| --- | --- |
| Boot | **The boot stick failed again**, the second test-tree boot of the day to do so: `error -71` at 2.45 s, re-enumerated at 3.0 s, more `-71` resets, `Cannot enable` at 8.0 and 10.1 s, then gone. The four daily-tree boots since 13:37 attached it (and passed 20 of 20 stress cycles), and so did the `-30` test-tree boot at 13:29, so the test tree does not always fail. The two trees carry the same USB-A PHY values; the failure comes before the headset codec (7.4 s) and Iris (15 s) start, so whether the test tree matters is open |
| 1 speakers | amplifiers `UNATTACHED` 25 s after boot, after the clash at 15.169 s; the tones played twice were **silent** (`pw-play` returned 0, no ASoC error) |
| 1 USB-C plug test | not run: the amplifiers were already off the bus |
| **2 headset** | **unchanged from `-28`; `-30`'s SoundWire port fixes changed nothing visible.** Codec attached on `swr2`. Jack controls stay `off`; `GE 35 Detected Mode` reads 3 plugged and still 3 after unplugging. The alert storm started at the plug and ran at about 50 `MAX_RETRY on alert read` a second until the reboot (7,020 in the first 2.5 minutes). Six streams of a left-only tone: 4 left, 2 right, with identical codec registers, so the swap is before SoundWire. The microphone records on `SWR_MIC0` (peak 32768) with heavy white noise; the button press was not seen (`headset-test-20261217T144712.txt`) |
| 3 Iris | **unchanged:** every H.264 session ends in firmware error `0x4000003` (`video-test-20261217T144949.txt`) |
| **5 pstore crash** | **fail: no record.** `echo c > /proc/sysrq-trigger` at 614 s; after the forced power-off, `/var/lib/systemd/pstore/` is empty and there are 0 `dump-type` variables, although `efi_pstore` was registered. The QSEECOM variable service (`qcom_qseecom_uefisecapp`) has no non-blocking `set_variable`; its write takes a mutex and allocates TrustZone memory with `GFP_KERNEL`, which cannot work from a panic. So EFI pstore cannot catch crashes on this laptop; `-n2` drops the idea |

## Suspend (daily tree, `suspend-test-20261217T145748.txt`)

Run from a text console with `--console`, the charger in, after the crash
test's reboot (the headset storm would have run through it on the test
tree). Suspend is masked again.

| Cycle | Result |
| --- | --- |
| `pm_test` freezer, devices | pass |
| rtc | came back after 16 s, woken by hand: `rtcwake` failed (`set rtc wake alarm failed: Invalid argument`); `rtc-pm8xxx` refuses alarms. Wake IRQ 163, the lid line (GPIO 92). CX and DDR sleep 2.4 s |
| lid (charger replugged asleep) | came back after 20 s, woken by the lid |
| button | came back after 16 s; the wake IRQ logged is the lid's |
| lid on AC, 3 minutes | came back after 179 s; **CX and DDR sleep about 136 s of it** (63 entries) |
| **drain, battery, lid closed, 10 minutes** | **froze**: the journal ends at `PM: suspend entry (s2idle)` (637.7 s); the owner forced a power-off at about 15:19 |

The owner's answers: screen, keyboard, touchpad, USB mouse and Wi-Fi back
after every cycle; power LED breathing and keyboard backlight off while
asleep with the lid open. Same as `-21` and `-26`: short cycles and AC come
back, a long sleep on battery does not. Whether it hangs going down, while
asleep, or on the way back cannot be told from the journal (it cannot write
while suspended).

`check-suspend.sh` asked about the fan, keyboard backlight and power LED in
cycles with the lid closed, where nothing can be seen, and about a fan that
is nearly silent. It now asks about the LED and backlight only in the
lid-open cycles, no longer asks about the fan, checks USB and Wi-Fi itself,
asks one question about the screen and input, and tries the RTC alarm
before saying that the alarm will wake the laptop.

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

**Next:** `build-next-glymur.sh` now forces `CONFIG_DRM_EFIDRM=y`, so
`-n2` shows where it stops. EFI pstore cannot catch a crash here (above),
so the photograph of the last screen is the record; at GRUB, raise
`loglevel=4` to `loglevel=7` with `e`.
