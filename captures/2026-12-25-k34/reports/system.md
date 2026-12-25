# System: suspend, Wi-Fi, Bluetooth, USB, logs (December 25, 2026, on `-34`)

Read only: nothing was suspended, changed, restarted or built. Sources: the persistent journal, `/var/log/glymur`,
sysfs/debugfs, Patchwork, GitHub mirrors. `lore.kernel.org` answered once, then refused (403), so mailing-list
coverage is Patchwork, mostly by title.

## 1. Most urgent: the laptop can suspend by itself, and `-34` has never suspended

- **Seen:** `sleep.target` and `suspend.target` are `static`, not masked. The owner kept suspend enabled at the
  end of the `-33` test, and the re-mask advised in `runbook-results-33` is not in place.
- **Seen:** GNOME has `sleep-inactive-battery-type 'suspend'` after 900 s; closing the lid suspends on battery and AC.
  On AC, idle suspend is off.
- **Seen:** `suspend_stats/success` is 0, and neither `-34` boot has a `suspend entry` line.
- **Risk:** long sleeps on battery froze on `-21`, `-26` and `-31`.
- **Now:** the main session holds an idle inhibitor for two hours. It does not cover the lid.
- **Next (owner):** until `check-suspend.sh --drain` has passed on `-34`, run
  `sudo systemctl mask sleep.target suspend.target`. That covers the lid too.

## 2. Suspend

The kernel prints each sleep period (`Timekeeping suspended for N seconds`). Added up, they give the real sleep
time per cycle. The drain cycles never logged an exit.

| Kernel, cycle | Script's time | Linux asleep | Sleep periods |
| --- | --- | --- | --- |
| `-21` rtc / lid / button / lid-ac | 62 / 45 / 26 / 95 s | 44.1 / 17.2 / 9.5 / 42.9 s | 1 each |
| `-31` rtc (lid open) | 16 s | 2.4 s | 1 |
| `-31` lid, charger to be pulled | 20 s | 2.5 s | 3 |
| `-31` button (lid open) | 16 s | 1.3 s | 1 |
| `-31` lid-ac | 179 s | 158 s | 12 |
| `-33` rtc / button (lid open) | 14 / 128 s | 0.5 / 1.1 s | 1 each |
| `-33` lid | 65 s | 18.8 s | 5 |
| `-33` lid-ac | 231 s | 192 s | 156, of which 138 under 10 ms |

**a. The lid line ends the lid-open sleeps (confirmed for `-31` and `-33`).** The kernel logs the lid's wake IRQ
directly before it leaves suspend-to-idle, after 0.5 to 2.4 s. `-21`, which never reached CX sleep, slept 9.5 s and
longer. This supports section 1 of `suspend-review-2026-12-25.md`. The cause is unproven. The PDC driver already clears the phantom
interrupt of a changed trigger type, so that simple explanation is less likely; a glitch at the first CX collapse
remains possible. No upstream fix found. A ThinkPad T14s Gen 6 report (Launchpad 2127013) has a similar 1 s wake,
but there disabling the lid wake-up did not help.

**b. Correction: the Wi-Fi card probably did not wake it on `-26`.** Section 2 of the review blames the Wi-Fi WAKE# line.
On `-31` the same cycle recorded the same line (IRQ 244, GPIO 148), but in this order: `resume from
suspend-to-idle` (457.986), then `Triggering wakeup from IRQ 244` (457.989). That trigger comes after the exit in every
`-31` cycle, while the card is powered up again: a by-product, not the cause.
- **Likely cause (inferred): the charger being unplugged**, which that cycle asks for. Afterwards `-26` and `-31`
  both read `Discharging`. The battery driver's supplies are wake-up sources, and that path logs no wake IRQ.
  On `-33` the cycle did not end that way.
- `-26`'s journal has no suspend lines left, so its order cannot be checked.
- **Next:** `check-suspend.sh` should save `/sys/kernel/debug/wakeup_sources` before and after each cycle. Posted
  patches (Vladyslav Tymoshchuk, v4, Dec 23) rework which of these supplies may wake the system.

**c. Deepest state: reached in suspend.** CX, AOSS and DDR sleep on `-26`, `-31` and `-33`; on `-33` lid-ac, 165 of
the 192 s asleep. In this boot all three counters are 0: the laptop has not suspended, and the screen, USB and
PCIe hold their votes while it is awake. With the lid closed, sleep periods end every 41 to 46 s, and every 1 to 4 s
early on, alike on `-31` and `-33`. The source is unknown.

**d. The freeze on battery: still open.** The journals stop at `suspend entry`. That does not show where it hung: the
later messages reach the disk only after a resume. `-34` cannot say more: `PSTORE_CONSOLE` is off. The
watchdog would not help either, as its driver stops it in suspend.
- **Cheap first test, no build:** 10 minutes asleep **on AC**, then on battery. The longest AC sleep so far is about
  3 minutes, so length and power source have never been separated.
- **Next build (Windows side):** a `ramoops` region in the test tree and `CONFIG_PSTORE_CONSOLE=y`. Whether that memory
  survives a long power press is unknown; test it first.

**e. Resume time** is about 2.1 s, mostly Wi-Fi: 0.53 s in `resume_early` and 0.91 s in `resume`.

**f. Wake-up sources now:** lid, power key, keyboard, touchpad, battery and UCSI supplies, `pmic_glink.ucsi.0`, three
remoteprocs, both PCIe ports, `mhi0`, six temperature sensors. Wake-on-Wi-Fi is disabled. The RTC cannot
wake it (`set rtc wake alarm failed: Invalid argument`, `-31`).

## 3. Wi-Fi: healthy while awake

- 5 GHz channel 56, 40 MHz, HE, 2 streams, -53 dBm, 516/459 Mbit/s, no beacon loss in 35 minutes. The access point's
  channel is 40 MHz, which limits the rate. PCIe: 8 GT/s x1 (the card's maximum), ASPM L1 and L1.2 on, no AER errors. Power save on.
- No `ath12k` failure in either `-34` boot. **`-34`'s recovery patches (`0124` to `0129`) have not faced a resume yet.**
- **Regulatory domain is `00` (world)** although the access point announces a country. 5 and 6 GHz are passive scan
  only, 20 dBm (6 GHz: 24). 6 GHz is allowed and connected in September; only 5 GHz entries are in the cached scan now.
  Why it stays `00` is unknown. Next: read whether `ath12k` starts its country scan for this chip.
- `txpower 16382 dBm` is a reporting fault. "0 retries" may mean little: a patch to count them was posted on Dec 23.
- **New upstream since Dec 24:** nothing merged. Posted and not in our notes: Julius Bairaktaris, "do not skip the reset for a
  crash during a restart" and "end a reset when the radios it restarted are back" (v2, 13/15 and 14/15, Dec 19).
  They change the recovery path that our `0128`/`0129` change; compare before the next build.

## 4. Bluetooth: healthy

- `hci0` is up, no errors in four boots. HP's patch `00206` and the board NVM `ornnv11.b17` load.
- **Correction to `status.md` line 159:** the calibration file is not missing any more. `ornbcscal11.b17` is absent and the
  driver then loads `ornbcscal11.bin`. The ROM-11 names are installed.
- LE Audio: the controller reports CIS and ISO broadcast support; BlueZ registers no LE Audio service with its default
  configuration. Untested; it needs LE Audio headphones.
- Audio offload: nothing new found. "HardwareOffload" in `bluetoothctl` is about advertising.

## 5. USB and PCIe

- All four controllers bound. Stick at 5 Gbit/s, camera at 480 Mbit/s. A hub with a full-speed receiver and a USB DAC
  enumerated on USB-C until it was removed at 1587 s. `error -71`: none in the last three boots, 43 in the `-33` suspend boot.
- NVMe: Gen4 x4 at boot. No AER errors.
- USB4: its power domains are off and `thunderbolt` finds no controller. Expected; Windows shows none either.
- No driver bound: the watchdog (known blacklist) and CoreSight trace blocks. The other hits are FastRPC child nodes and the CPU timer.

## 6. Logs: this boot and the last three

| Points to a real fault | Meaning |
| --- | --- |
| `-33` suspend boot: `failed to start mhi`, `error -71`, `vblank timeout` | the known resume faults; retest on `-34` |
| `7630000.soundwire: link failed to disconnect` (2 per boot, 16 in the suspend boot) | headset bus, since `-33`. Possible fix: Dmitry Baryshkov, "decide on clock stop when suspending" (Dec 16); untested here |
| `FAT-fs (sda…): Volume was not properly unmounted`, every boot | the boot stick (57 GB) has FAT partitions marked dirty. It is the only boot loader: check it from Windows |
| `90-glymur-nvme-speed.rules: Could not chase sysfs attribute` | our own rule for a switch that is built out; remove it |

**New in `-34`'s boots, explained by what was being done:** two `dpu_crtc_get_intf_mode` warnings at 2072 s (a `cat` of a
display debugfs file); `PUSH_IDLE pattern timedout` 3 s after the hub was removed; `cpufreq transition table exceeds
PAGE_SIZE` (a statistics file, inferred); Iris errors and an `ffmpeg` abort (video tests); FastRPC errors (NPU tests); the `glymur_hwkey` taint
in the boot before. No SMMU fault, hung task or stall found.

**Harmless:** dummy regulators for PCIe, HID and GPU; `SPI 4115 out of range`; SCMI "regular messaging"; Zap shader; device-link
lines; `aux_bridge -ENODEV`; 10 AppArmor denials for `lsusb`.

**Userspace**
- `snap.prompting-client` fails 6 times per login, then stops: it needs an AppArmor feature this kernel lacks.
  Fix: `systemctl --user mask snap.prompting-client.daemon.service`.
- `geoclue` times out at 99 s; not examined.
- `apport-autoreport` fails because crash uploads time out. Reports of `ffmpeg` and `timeout` are **marked for upload to
  Ubuntu**; the owner may want automatic reports off.
- `systemd-backlight` for the keyboard: known, harmless.

## 7. Upstream since the base of `-34`

- **qcom-next:** its head is identical to our base `8f886faff6c7`.
- **Mainline:** no new `ath12k`, MHI, `dwc3` or PDC fix since the last check.
- `659ec6aafb18` ("Fail system suspend if driver PME_Turn_Off fails") is no danger by its text: the `Timeout waiting for L2
  entry` our Wi-Fi port logs in suspend stays non-fatal.
- By title only: Liviu Nicoara, `pmic_glink_altmode` locking and "drm/msm/dp: skip the link teardown after a failed enable"
  (Dec 24), for external monitors; Gopi Kanala, SoundWire wake IRQ (v4, 3/4), for the headset.

## Next steps by value

1. Mask suspend until it is tested (section 1).
2. Owner, work saved: `check-suspend.sh` on `-34`, then 10 minutes on AC, then `--drain`.
3. `check-suspend.sh`: record `wakeup_sources` and the sleep periods; do not trust the wake IRQ alone.
4. Next Windows-side build: `ramoops`, `PSTORE_CONSOLE`, Bairaktaris' two patches against ours, SoundWire clock stop.
5. Remove the old NVMe rule, mask the snap unit, check the boot stick from Windows. Then the Wi-Fi country code.
