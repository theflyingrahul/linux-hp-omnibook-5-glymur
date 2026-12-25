# Project Status

## Current state (2026-12-23)

Ubuntu 26.10 on the internal SSD (upgraded from 26.04 on 2026-10-21), booted
from the USB stick's GRUB with the daily device tree
(`dts/qcom/mahua-hp-omnibook-5-bf1xxx.dts`) or the test tree, which adds what
is being tested. Kernel `7.4.0-rc3-glymur-26` was the first
on Linux 7.4 (results in `docs/runbook-results-26-2026-11-22.md`). Kernel `-25` (`7.4.0-rc3-glymur-25`)
moves the base to Qualcomm's qcom-next on Linux 7.4-rc3 (`c6989d230fe6`), with
`patches/kernel/` rebased; it supersedes `-24`, which was never booted. From
`-25` the daily tree also carries the PMK8850 (power key) and the USB-C
repeaters' supplies. `-26` adds two test-tree changes (the headset codec node for 7.4, an `i2c5` scan). Tests: `docs/linux-runbook-26-2026-11-21.md`. Kernel `-27` (`7.4.0-rc5-glymur-27`, 2026-12-15, booted once on the test tree; results in `docs/runbook-results-27-2026-12-15.md`) moves the base to qcom-next on 7.4-rc5 (`65efa5be073d`) with 20 accepted fixes added (`docs/upstream-check-2026-12-15.md`). From `-25` on, the device trees inherit Linux-controlled RPMh rails from the common Glymur grid (`docs/regulators-cob-2026-12-15.md`); `-26`'s test and A/V trees ran with them on 2026-11-22. `-27` adds the ADC driver and HP's USB-A PHY values that `-26`'s results asked for. The device tree was audited against HP's firmware the same day (`docs/dt-audit-2026-12-15.md`); tests: `docs/linux-runbook-27-2026-12-15.md`. Kernel `-28` (`7.4.0-rc5-glymur-28`, 2026-12-15; booted on the test tree 2026-12-16, results in `docs/runbook-results-28-2026-12-16.md`) moves to qcom-next's snapshot `0abb9e44ed4a`, drops the GPU cap from the daily tree, and reads the clock through the ADSP's ACPI bridge, as Windows does (`docs/rtc-2026-12-15.md`); tests: `docs/linux-runbook-28-2026-12-15.md`. Kernel `-29` (`7.4.0-rc5-glymur-29`, built and staged 2026-12-17) moves to qcom-next's snapshot `e5860b907829`. It reads the clock as HP's EliteBook X G2q does: the PMK8850 RTC with its offset in `RTCInfo`, which the installer creates (`docs/rtc-2026-12-16.md`). It drops the ACPI-bridge request, carries DisplayPort and HP's USB-A PHY values in the daily tree, and merges the A/V tree into the test tree; tests: `docs/linux-runbook-29-2026-12-16.md`. The last kernel booted is `-31` (`7.4.0-rc5-glymur-31`, 2026-12-17; `docs/runbook-results-31-2026-12-17.md`). Kernel `-32` (`7.4.0-rc7-glymur-32`, built and staged 2026-12-22, not booted) moves to qcom-next on 7.4-rc7 (`04b1f42c4d2d`) and adds a posted fix for the speaker bus clashes. Kernel `-33` (`7.4.0-glymur-33`, built and staged 2026-12-23) replaces it: final Linux 7.4 (`36a13cf6e949`) and four more fixes, among them the panel's colour depth and three GPU thermal zones; tests: `docs/linux-runbook-33-2026-12-23.md`. The last kernel booted is `-33` (2026-12-24, daily tree; `docs/runbook-results-33-2026-12-24.md`). Kernel `-34` (`7.4.0-glymur-34`, built and staged 2026-12-24, not booted) moves to `8f886faff6c7` and adds eleven patches, most for the Wi-Fi failure on resume and one for a hardware video experiment; tests: `docs/linux-runbook-34-2026-12-24.md`.
Evidence for each line is in the linked notes; the sections after this one
are the history. Open work is tracked as GitHub issues: issue #28 maps
every device Windows enumerates to its Linux state and its issue. What is
not figured out yet, kernel and userspace: `docs/hardware-gaps-2026-12-25.md`.

| Subsystem | State | Notes |
|---|---|---|
| CPUs, NVMe | Working | 12 cores; CPU idle `WFI` and `cpu-sleep-0`. Cluster and system idle are PSCI OS-initiated power-domain states (`cluster_cl5`, `domain_ss3`), set up on every device-tree boot ("Initialized CPU PM domain topology using OSI mode"); whether they are entered is counted by the boot report from `-15` (issue #14). The old "no cluster idle" came from the ACPI boot |
| CPU frequency scaling | Working | SCMI with polling (`arm,no-completion-irq`); `docs/gpu-bringup-2026-09-29.md` **`-27`, 2026-12-15:** still needed. The test tree without it times out on SCMI instance 0's performance protocol, and no cpufreq policy registers (`docs/runbook-results-27-2026-12-15.md`) **`-28`, 2026-12-16:** still fails with `scmi-cpufreq` built in. SCMI raw mode shows the CPUCP answers performance requests in shared memory at once but raises the doorbell only for the base protocol, so the polling property is needed for good (`docs/runbook-results-28-2026-12-16.md`) **`-29`, 2026-12-17:** the second CPUCP mailbox's 2,555 interrupts a second (channel 0 alone) are SCMI replies to the memory-latency devfreq driver, which reads 10 CPUCP monitors every 2 ms only to report the CPUCP's own votes. `-30`'s runbook A2 measures the cost through `polling_interval` **`-30`, 2026-12-17:** 2,583 interrupts a second at 2 ms, 9 at 1000 ms; battery power 4.73 W against 4.37 W over one minute each, confounded by drift, so the saving is at most about 0.36 W (`docs/runbook-results-30-2026-12-17.md`). `-31`'s kit adds `check-memlat-power.sh`, an alternating A/B over several minutes a window |
| Thermal sensors | Working | SoC TSENS zones; EC thermistors through the EC driver; HP's four skin-temperature zones (`ec-therm1…4-thermal`) register on `-16`'s test device tree. 120 s on all 12 cores peaked at 67 °C, below every passive trip (`docs/thermal-skin-2026-10-20.md`) **`-26`:** the PMH0110 temperature alarm stays deferred on 7.4, which wants the PMK8850 ADC (`CONFIG_QCOM_SPMI_ADC5_GEN3`, not built). |
| Internal display | Working | eDP, 2 lanes at 2.7 Gb/s, backlight over DP AUX; needs `backports/0001–0002`; `docs/edp-display-working-2026-09-29.md` **2026-12-23:** the first enable after boot drives the panel at 18 bpp (6 bits per colour) although the link has room for 24; the logs of 2026-09-29 show it and the code was the same up to `-32`. `-33` carries the mainline fix (`backports/0116`). **`-33`, 2026-12-24: pass,** `bpp = 24` before the first blank and after a blank and wake (`docs/runbook-results-33-2026-12-24.md`) |
| GPU | Working | Adreno X2-85 (chip `0x44060030`, 15.75 MB GMEM), GNOME Shell and `glmark2` on Mesa main; `docs/mahua-gpu-2026-09-30.md` **`-17`, 2026-10-23:** one GPU lockup (`ptyxis`, recovered with `cx gdsc didn't collapse`) in the same three seconds as an audio DSP stall (`docs/runbook-results-17-2026-10-23.md`). **`-18`, 2026-11-05:** glmark2 10713 and 10698, `vkcube` 1000 frames, no hangcheck or GPU error in three boots. **`-27`, 2026-12-15:** the test tree's 1.55 and 1.7 GHz OPPs work. The GPU holds 1.7 GHz under load, glmark2 scores 15548 (14338 at the 1.35 GHz cap) with no faults, no corruption and a normal deck temperature. So the 1.35 GHz cap can go (`docs/runbook-results-27-2026-12-15.md`). **2026-12-23:** `gpuss-2` to `-4` had no passive trip; `-33` adds it (`backports/0117`). **`-33`, 2026-12-24:** all five `gpuss` zones throttle the GPU's devfreq at 95 °C; glmark2 14505 at 1.7 GHz (`docs/runbook-results-33-2026-12-24.md`) |
| External displays | Working (daily tree from `-29`) | DP alt mode on both USB-C ports in the `-15` test device tree, as on HP's EliteBook X G2q and the ThinkPad T14s Gen 7. Plugging a monitor or adapter on 2026-10-20 failed the EDID read and the display controller then timed out until the machine hung and reset (`docs/runbook-results-2026-10-21.md`); do not plug displays into the test tree. Kernel `-16`'s test tree has DisplayPort off again; the cause is a DP alt-mode/AUX failure plus a display path that commits to a dead link, and Qualcomm's newer Glymur DP PHY series does not merge into our base blindly (`docs/kernel-16-plan-2026-10-21.md`) **`-28`, 2026-12-16: works.** On the A/V test tree, a monitor on a USB-C hub's HDMI output came up as `DP-1` (left port) and `DP-2` (right port). The EDID was read, GNOME extended the desktop to it, 75 Hz worked where the monitor offers it, hot-unplug and replug worked, and there was no error or hang. DisplayPort audio is not wired yet (`docs/runbook-results-28-2026-12-16.md`) **`-29`:** moves to the daily tree, as the A/V tree ran it (two lanes, the combo PHYs without mode-switch). |
| Keyboard, touchpad | Working | I²C HID **2026-12-15:** the owner reports rare cursor jumps on Linux (not on Windows); not caught yet. Candidates and the recorder it needs: `docs/camera-shutter-presence-2026-12-15.md` |
| Touchscreen | Working | tested by hand on the `-15` test device tree, 2026-10-21 |
| Lid | Working | `gpio-keys`, GPIO 92 |
| Hotkeys | Working | **`-18`, 2026-11-05:** F9 arrives as `KEY_MICMUTE` from the EC input device ("HP OmniBook 5 EC hotkeys"), now that the driver reads EC events from register `0x00` (`upstream/qcom-next/0005`). From the keyboard: F3/F4 brightness, F6 mute, F7/F8 volume, F10 play/pause; F1 (Meta+P), F2, F11 (LCtrl+F17), F12 (SysRq) and the Copilot key (Meta+LShift+F23) arrive as key combinations; F5 sends nothing (the EC handles the backlight itself); Fn+F1…F12 give plain F1…F12 (`captures/2026-11-05-k18/hotkeys-*.txt`). Whether GNOME acts on F11 and the Copilot key is not checked |
| Keyboard backlight | Partly | F5 and the auto-off run in the EC; Linux reads the level and sets the timeout |
| Fan, EC temperatures, mute LEDs | Working | HP EC driver (`upstream/qcom-next/0004–0005`) on `-16`: fan, four thermistors, the skin-temperature zones, both mute LEDs (they follow the desktop's mute), backlight level and timeout. `-15` lost it to over-long zone names. Its event line fired about 9 times a second on one unacknowledged event, from the wrong-register read above; `docs/ec-2026-09-30.md`, `docs/audit-2026-10-22.md`. Fixed from `-17`; on `-18` the line is quiet (2 interrupts, unchanged over 10 s) **2026-12-17:** EC series v2 sent upstream; the automated review found six driver issues (the serious one: an event pending at probe or resume blocks all later events on the edge-triggered line), fixed with one more of our own in v3 and in `0005`, to be boot-tested on the linux-next test kernel (`docs/linux-runbook-next-2026-12-17.md`). |
| Wi-Fi | Working | QCC2072 on `ath12k`, generic board data unless HP's is added (`scripts/linux/ath12k-board-add.py`) |
| Bluetooth | Working | QCC2072, `hci0`; A2DP playback to headphones works (2026-10-21). Firmware compared on 2026-11-06 (issue #23): HP's patch (`BTFW.ORNE.1.1.0-00206`) and linux-firmware's `qca/ornbtfw11.tlv` (`00355`, newer) are the same chip and ROM 1.1; each NVM carries its patch build in tag 1, so HP's and linux-firmware's generic NVMs differ in 21 of 92 tags by release; HP's board-0x17 NVM (`clnbtnv10.b17`, installed as `ornnv11.b17`) differs from HP's generic one only in tag 56 (`PPP` → `PC7`) and one byte of tag 224. This laptop runs HP's matched pair; linux-firmware's pair also works, and it ships `ornbcscal11.bin`, which ours lacks |
| Battery, AC, USB-C charging | Working | PMIC GLink on the ADSP; `upstream/qcom-next/0001` fixes charging; a battery-manager hang seen on `-11` did not recur on `-12`. The charger unplug/replug test has no record since 2026-09-30 and was not run on `-18` **`-28`, 2026-12-16: regression.** `qcom-battmgr-bat` reads everything but `present`=0, so UPower and GNOME show no battery. The battery drivers are unchanged from `-27`; the suspect is `glymur-bringup/0007`'s ACPI-bridge request. Charging over PD works (48 W); `qcom-battmgr-ac`/`-usb` read `online=0` while charging (`docs/runbook-results-28-2026-12-16.md`) **`-29`:** the bridge request is gone (`docs/rtc-2026-12-16.md`); `present` decides whether it was the cause. **`-29`, 2026-12-17: still `present`=0** without the bridge request, so it was not the cause (`docs/runbook-results-29-2026-12-17.md`). **`-30`, prepared 2026-12-17:** the likely cause is qcom-next's FROMLIST "stop faking battery presence" (`32b50e1d34a9`, in every base since `-27`): it asks the firmware for `BATT_PRESENT` and takes the value without checking the reply's result. `upstream/qcom-next/0014` checks it and keeps the battery on a firmware error; `glymur-bringup/0009` logs the raw reply (`docs/linux-runbook-30-2026-12-17.md`). **`-30`, 2026-12-17 (test tree): still `present`=0.** The raw reply is `value 0 result 0`: the firmware answers and says no battery, so `0014` guards the wrong case. Next is Windows' route through the ADSP's ACPI bridge (`0x10100`) (`docs/runbook-results-30-2026-12-17.md`). **`-31`, prepared 2026-12-17:** Windows sees the battery through HP's ACPI bridge on the same firmware, and mainline never sends the presence query, so `upstream/qcom-next/0015` reverts it (the battery is present once `BAT_INFO` answers); `-30`'s check and debug line are archived. Also `backports/0114`, linux-next's stable lock fix for the notification request (`docs/linux-runbook-31-2026-12-17.md`). **`-31`, 2026-12-17 (daily tree): pass.** `present=1`, UPower and GNOME show the battery, and the state follows the charger on either USB-C port. GNOME's "Maximise charge" does not remove the charge limit: the driver turns UPower's start 0 into "resume below 50%", which the firmware keeps across reboots, so charging stays paused (`docs/charge-limit-2026-12-17.md`). (`docs/runbook-results-31-2026-12-17.md`) |
| USB-A | Working, intermittent at SuperSpeed | The boot stick enumerates at SuperSpeed, but on 2 of 13 logged boots it did not stay there from power-on: `-14` fell back to high speed after 13 minutes; on `-21` it was gone for the whole boot. HP's ACPI tunes this port's USB3 receiver (`PHYC`, two lane-A values) and Linux did not. `-23` applies HP's values in the test device tree only, as an A/B test against the daily tree; the boot report counts link errors on every boot. On `-23`, `--ss-stress` retrained SuperSpeed 20 of 20 times with HP's values (test tree) and with Linux's (daily tree), so the test does not tell them apart; the boot report's per-boot count decides. **Full speed fails on USB-A:** a receiver works for about a minute, then resets every few seconds and reads corrupted descriptors. The USB-A eUSB2 PHY has no repeater in the device tree, and its repeater is not identified (`docs/runbook-results-23-2026-11-21.md`). `docs/usb-a-superspeed-2026-11-11.md`, `docs/usb-a-bringup-2026-09-29.md`. The repeater is most likely a PTN3222 on `i2c5` (HP's `I2C6`), as on the Glymur CRD and Mahua T14s; `-26`'s test tree scans it (`docs/usb-a-repeater-2026-11-21.md`) **`-26`, 2026-11-22:** nothing answers at `0x40`–`0x4f` on `i2c5`, so no PTN3222 there. The SuperSpeed stress passed 20 of 20, but with Linux's values: `-25` dropped HP's override from the test tree by mistake (`docs/runbook-results-26-2026-11-22.md`). **`-27`, 2026-12-15:** with HP's values back in the test tree, both applied and read back, 20 of 20 at SuperSpeed and no link errors. The comparison run with Linux's values on the daily tree is next (`docs/runbook-results-27-2026-12-15.md`). |
| USB-C data | Partly | both ports work at high speed and SuperSpeed, and role switches are stable since `-12` (`backports/0015–0016`). Full- and low-speed devices failed with `error -71` up to `-18` (`docs/usb-dwc3-crash-2026-09-30.md`); on `-23` a full-speed receiver enumerated at the first attempt on both ports (one plug each, the first test since `-20`'s PHY SE0 timeout and repeater rail; `docs/runbook-results-23-2026-11-21.md`). From `-25` the daily device tree has the repeaters' supplies (LDO7_B, L15B) that the test tree had then **`-26`:** SuperSpeed on both ports; the receiver at full speed on both, but behind a hub. |
| Camera | Working | RGB (640x480 colour) and IR (400x400 grey) frames captured with ffmpeg on 2026-10-21; Camera app not tried **`-26`, 2026-11-22:** works on the A/V tree. No shutter sensor is visible to Linux: the UVC `privacy` control reads 0 open and closed. GNOME Snapshot found a camera only after WirePlumber was restarted (libcamera, `uvcvideo`). **`-27`, 2026-12-15 (correction):** the shutter **is** reported. While the camera streams, `privacy` goes to 1 about 0.6 s after the shutter closes and back to 0 when it opens; read idle, it is always 0. WirePlumber misses the cameras at login because it starts before the session's ACL on `/dev/media*` (`Permission denied`); after a restart GNOME's camera app works (`docs/camera-shutter-presence-2026-12-15.md`). |
| Audio | Partly | Kernel `-16` test device tree: the speakers play (both WSA884x on `swr0`, reset through LPASS TLMM 12, supplies L15B and L18B always on at HP's voltages) and the two microphones record. The speaker and microphone names and the F6/F9 LEDs follow the desktop's mute; the card's Windows name did not apply (rule fixed, not yet installed). After the SoundWire bus idles, the amplifiers detach and take about 25 s to re-attach, so a first sound can be lost. HP's DSP tuning is not carried yet (#2); the speakers are quiet because the card driver caps them (PA 0 dB, digital −3 dB) until speaker protection runs, planned in `docs/speaker-protection-2026-11-10.md`; the headset jack (WCD9378) waits on unposted LPASS patches. **`-23`, 2026-11-21:** with the full RX and TX route set directly on the card, the headset plays (left and right possibly swapped, to recheck) and its microphone records on `SWR_MIC0`; jack detection (`GE 35 Detected Mode` stays 0) and the button do not work yet (`docs/runbook-results-23-2026-11-21.md`). Notes: `docs/audio-headset-path-2026-10-17.md`, `docs/audio-mute-leds-2026-10-20.md`, `docs/audio-speakers-down-2026-10-21.md`, `docs/runbook-results-16-2026-10-21.md` **`-17`, 2026-10-23:** the DSP's APM and power manager stopped answering at 815 s on the first boot; on the second, WirePlumber's v4l2 monitor (blocked by the Iris codec) stalled the session until it was disabled; once the session ran, the DSP stalled again, and a DSP stall freezes input and the GPU through the clock prepare lock (`docs/runbook-results-17-2026-10-23.md`). **`-18`, 2026-11-05** (`backports/0038–0039` out, Qualcomm's GPR probe-race fix in the base): no `CMD timeout` at boot or later and no parity error in three boots (about 4 and 24 minutes, and at least 12), nor across three WirePlumber restarts with a tone playing; left and right tones on the right sides, muted recording silent, both mute LEDs follow the desktop. One SoundWire bus clash at 17 s on the first `-18` boot. Short runs against `-17`'s stall at 815 s, so the bisect is not settled. **`-26`, 2026-11-22:** the headset codec binds on 7.4. Left/right still swap per stream, before SoundWire (codec registers identical). Jack detection, the headset microphone and the button fail. Plugging in started an alert-read storm on the headset bus (`MAX_RETRY on alert read`, about 50 a second until reboot). **`-28`, 2026-12-16:** the newer jack-detection code changes nothing visible. `GE 35 Detected Mode` reads 3 plugged or not, and Selected Mode writes return EBUSY. The button and the alert storm are unchanged, and so is the per-stream left/right swap. The microphone records taps through heavy noise, with mic bias on a dummy regulator (`docs/runbook-results-28-2026-12-16.md`). On the `-28` A/V-tree boot the speaker amplifiers failed to attach at first use: write-FIFO overflow, `pm_runtime_get` -61. They worked on the test-tree boot just before. **`-30`:** `backports/0112–0113`, two stable SoundWire fixes from linux-next: Glymur's device tree marks most ports' `offset2` unset (`0xff`), and the driver wrote that 255 into the port control register. **`-31`, 2026-12-17:** the speakers play, left and right on the right sides, on a boot without a clash. The bus clashes that make the amplifiers drop off follow the audio stack opening, closing or reconfiguring the speakers: session start (`sound.target`), a text-console switch, a test tone, and GNOME's USB plug sounds (which first made USB-C look like the trigger). The headset is unchanged after `-30`'s SoundWire fixes (jack detection, button, alert storm, per-stream swap). Suspend: short cycles and AC come back (CX and DDR sleep 136 s of 179 s on AC); the 10-minute drain on battery froze at `PM: suspend entry`, as on `-21` and `-26`. EFI pstore cannot record a crash (QSEECOM cannot write from a panic) (`docs/runbook-results-31-2026-12-17.md`). **`-32`, built 2026-12-22, not booted:** `backports/0115` makes the SoundWire driver wait for the link to stop before its clock is gated, the likely cause of the clashes (`docs/upstream-check-2026-12-22.md`). **`-33`, 2026-12-24 (with `0115` and `backports/0118`): no clash or parity error in a 35-minute boot;** `check-speaker-cycle.sh` 100 of 100 tries clean, including after four text-console switches, both amplifiers attached throughout. 11 minutes of playback, a pause long enough for the bus to suspend, and a track switch logged no DSP error. The headset bus logs `0115`'s new `link failed to disconnect` at each of its runtime suspends seen (four), the speaker bus never (`docs/runbook-results-33-2026-12-24.md`). |
| Video decode/encode | Decode working in a test, encode failing | **`-34`, 2026-12-25:** H.264, HEVC, VP9 and AV1 decode in hardware up to 4K, the last three also in 10-bit, on the test device tree with the late core ID; every frame identical to software. It needs a debug option. GStreamer decodes with it; `ffmpeg` fails often, by a race in how iris reports the format change. Encoding (H.264, HEVC) fails at the start of the compressed port, and the first session after a failed encode crashes the firmware once (`docs/video-late-core-2026-12-25.md`). Before that: **2026-12-24, cause found:** HP's video firmware reads the chip's fuse word as "core 0 disabled" and refuses it on the command path Linux uses; Windows runs on that core through another path. A driver-side way around it is in `-34` to be tried (`check-video.sh --late-core`); otherwise it needs a firmware fix (`docs/video-iris-firmware-2026-12-24.md`). Iris with HP's `qcvss8480.mbn`: on `-15` the second video core's GDSC stayed off; on `-16`, with one core, the firmware answered "Configured core 0 is not supported". Iris is off again in the test device tree and the one-core patch is dropped. Software decoding works (Firefox). `docs/video-iris-2026-10-20.md`, `docs/audit-2026-10-22.md`. Off in `-18`'s test device tree (it blocked WirePlumber on `-17`). `-24`'s A/V tree uses Qualcomm's posted Mahua Iris data (one core, `backports/0089–0091`) **`-26`, 2026-11-22:** with Qualcomm's Mahua data the firmware boots and the decoder and encoder register, but H.264 sessions end in firmware error `0x4000003`. `check-video.sh --mahua`'s no-hardware-core trial faulted in the apps SMMU and deadlocked it until a reboot; that trial is removed. |
| Sensors | None present | 2026-11-06: HP installs Qualcomm's CRD "nosensor" sensor configuration and Windows' sensor API lists no sensors; the human-presence feature needs an always-on MIPI camera, and this laptop's cameras are USB. Windows' occasional self-locking is Bluetooth Dynamic Lock. Issue #21 closed **2026-12-15:** the owner saw Windows lock with the phone next to the laptop, so the lock's cause is to be rechecked on Windows (settings, HP software, event log); still no sensor hardware (`docs/camera-shutter-presence-2026-12-15.md`) **2026-12-17:** no app uses the camera, so nothing watches for presence. With the camera shutter closed, a keypress returned straight to the desktop: Windows was not locked. It was the 3-minute idle screen-off (Modern Standby "Idle Timeout"), whose wake does not require sign-in here (`docs/windows-lock-2026-12-17.md`). **2026-12-17, traced to the evidence:** the three Sensors devices are software endpoints. The presence sensor (`QCOM0FF8`) waits for the always-on camera service (`QCOM0FEC`), which depends on the CRD's MIPI camera devices that HP's DSDT turns off. The two platform devices (`QCOM0693` lid, `QCOM0694` base) are the ADSP sensor core's clients, and HP's `nosensor` registry has no sensor drivers. Windows' sensor API returns no sensor of any type (`docs/sensors-2026-12-17.md`). |
| NPU | Working in tests with a patched library | **`-34`, 2026-12-25, run:** our own unsigned module works on the NPU, vector results equal to the CPU's. llama.cpp hangs with Ubuntu's library, because HP's DSP firmware uses a queue mode that the Linux FastRPC library does not support (qualcomm/fastrpc issue 377). With a patched private copy and 64-bit DMA off, all 441 comparisons with the CPU pass and Qwen3 0.6B runs: 11033 tokens a second read and 211 written, against 1277 and 195 on six CPU cores (the first CPU numbers, 112 and 26, were spoiled by an interrupt storm). The default mode is about 6% worse in perplexity than the CPU; `GGML_HEXAGON_MM_FWHT=2` is as good, at 9526 tokens a second read. A model split between NPU and CPU gives garbage. `docs/npu-first-work-2026-12-25.md`. Before that: The CDSP boots with HP's signed firmware, and FastRPC answers from userspace: Hexagon v81, 8 MiB VTCM, unsigned code accepted (`-20`, `-21`). No work has run on it yet. **2026-12-25:** Qualcomm's AI Runtime is not needed. llama.cpp's Hexagon backend is built and in `-34`'s kit; `check-npu-run.sh` compares its results with the CPU's, not run on the laptop yet (`docs/hardware-gaps-2026-12-25.md`) |
| RTC | Working (`-29`) | Every boot starts at the same wrong time, and on `-23` Ubuntu's chrony then fails NTS until the time is set another way. HP's firmware has no `RTCInfo` UEFI variable, and the ADSP's PMIC GLink RTC service does not answer Qualcomm's driver; Windows reads the time through the ADSP's ABD interface (`\_SB.PRTC`, offset `0x30200`). `-24`'s test tree enables the PMK8850 RTC read-only as `rtc1`, to measure whether its counter or an SDAM offset gives wall time, which would make it a device-tree fix (`docs/rtc-2026-11-21.md`) **`-26`, 2026-11-22:** the counter runs at 1 Hz with a fixed offset (wall time = counter + 1786159741 s), and no SDAM word holds it: no device-tree fix; next is the ABD time request. **`-28`, 2026-12-15:** Windows' `_GRT` path traced: a PMIC GLink read under owner `0x800e` (opcode `0x101`, address `0x30200`), which `glymur-bringup/0007` adds to `rtc-qcom-glink`; a boot service sets the clock from it (`docs/rtc-2026-12-15.md`). Not booted yet. **`-28`, 2026-12-16:** the bridge answers, but not with the time (`-5`); the driver falls back to the RTC service, which still times out (`docs/runbook-results-28-2026-12-16.md`). **`-29`, 2026-12-16:** the device-tree route of HP's EliteBook X G2q instead. The PMK8850 RTC with `qcom,uefi-rtc-info` as `rtc0`; the installer creates the missing `RTCInfo` variable once, with `-26`'s offset. Linux keeps the RTC in UTC, while Windows keeps its own offset in the ADSP. The bridge patch is archived and `rtc-qcom-glink` is off (`docs/rtc-2026-12-16.md`). **`-29`, 2026-12-17 (test tree): working.** `rtc0` set the time at boot, 19 s fast after 25 days (about 0.76 s a day); `check-rtc.sh --set` brought it to 0 s once `util-linux-extra` (`hwclock`) was installed. Windows' clock not yet checked (`docs/runbook-results-29-2026-12-17.md`). From `-30`'s kit, `check-rtc.sh --set` works without `hwclock`; the kernel also writes `rtc0` every 11 minutes while chrony's `rtcsync` is on. **`-30`, 2026-12-17:** the `RTC_SET_TIME` path works (run with `hwclock` out of `PATH`), and `rtc0 - system` read 0 s 80 minutes after `-29`'s `--set` (`docs/runbook-results-30-2026-12-17.md`). |
| Suspend | Partly | `-20`: Tyler Baker's Glymur xHCI reset on resume, Abel Vesa's Wi-Fi and UCSI resume fixes, PCIe GDSC collapse voting; `check-suspend.sh` runs three supervised cycles and logs the RPMh sleep counters **`-26`, 2026-11-22:** on AC, four cycles came back, and for the first time the SoC reached CX, AOSS and DDR sleep (110 s of 157 s in the long cycle). The 10-minute cycle on battery froze at `PM: suspend entry`, as on `-21`. **`-33`, 2026-12-24:** four cycles slept and came back, with CX, AOSS and DDR sleep for 165 of 231 s on AC, but in the third the Wi-Fi firmware did not start: about 114 s awake with a dark screen, then no Wi-Fi. `-34` carries fixes (`backports/0120–0122`, `0124–0129`), not booted yet. The boot stick also dropped off USB after the fourth resume. The battery cycle was not run. Suspend was left unmasked after the test (`docs/runbook-results-33-2026-12-24.md`). **2026-12-25, logs read again:** from `-26` on, every sleep with the lid open ended by itself after 1 to 2 s on the lid line; `-34` does not change that (`docs/suspend-review-2026-12-25.md`). |
| TPM | Not working | TPM2 start method 9 (vendor-specific), no Linux driver. Kept off on purpose: Qualcomm's posted driver needs a TrustZone service HP's firmware lacks, and the TPM was thought to keep its state through Windows-side listeners, a BitLocker risk. **2026-12-24:** a trace on Windows shows that TPM reads need no listener, and the files on C: are too old to hold its state (`docs/tpm-2026-12-24.md`); a read-only Linux test is built for `-34`, not run (`check-tpm-read.sh`). Earlier notes: `docs/tpm-2026-11-06.md` |

ACPI boot (no device tree) also reaches a desktop with input, Wi-Fi, the EC
and the lid, through the interim drivers in `patches/kernel/glymur-bringup/`;
it is a fallback, not the upstream route.

## Earlier state (2026-09-27)

These run under the stock Ubuntu 7.0 live kernel with the out-of-tree ACPI
modules (`scripts/linux/glymur-acpi-input/`):

- ACPI boot without a DTB, with 12 CPUs, NVMe, the right USB-A port and the
  UVC camera;
- keyboard, touchpad and touchscreen;
- Wi-Fi scanning with HP board data;
- the EC bus over GPI DMA, which brings EC thermal zones, fan RPM and lid
  events;
- per-core CPU idle with the BIOS-gated `_OSC` override.

The same logic is now confirmed on the qcom-next boot kernel
(`7.3.0-rc2-glymur`), first booted from the Ubuntu root on SSD partition 5:
input, the EC bus/thermal/fan, and CPU idle all carry over, and Wi-Fi now
fully associates (not just scans).

Still missing, mostly on the device-tree/remoteproc path:

- battery, AC and the RTC (PMIC GLink on the ADSP);
- USB-C;
- the native GPU;
- audio (SoundWire behind LPASS);
- Bluetooth (a GENI UART, the same ACPI pattern as I²C; see the Windows
  evidence review);
- CPU frequency scaling (no `_CPC`) and cluster idle;
- suspend and the TPM.

**Device tree (2026-09-28):** the owner chose the DT route. A review before
the first boot corrected the SoC to Mahua (DSDT `SDFE` 0xA8). It also
disabled the GPU, which msm would have bound into the display device,
`uart21` and, in the minimal DT, `dispcc`. PERST#/WAKE# are confirmed from
HP's DSDT. Kernel `7.3.0-rc2-glymur-3` carries the corrected DTBs; the `-2`
DTBs must not be booted. See `docs/device-tree-review-2026-09-28.md`.

**First DT boots (2026-09-28):** the minimal DT is now the working
baseline — CPUs, NVMe, native DT input (keyboard/touchpad/touchscreen),
thermal, cpuidle, and Wi-Fi all carry over from the ACPI results, on the
firmware framebuffer. The full DT reached userspace cleanly (SoCCP, ADSP
and CDSP all attached with HP's signed firmware) but the eDP panel stayed
dark; the review's GPU-component fix held (that predicted failure mode
did not recur). The panel fails eDP clock recovery. The two-rail
regulator fix proposed that day is reverted: the firmware keeps those
shared rails on (the minimal DT's framebuffer and the Wi-Fi PHY run on
them), and the fix would have voted them off on every eDP shutdown. The
cause is open. A display lab is staged on the USB: one boot that captures
the firmware's working eDP registers and tries ten variants at runtime
(Windows' five display rails, SSC, swing tables, the firmware's TX values,
lanes, rate, lane map). A DT boot still has no USB, GPU or audio. See
`docs/device-tree-first-boot-2026-09-28.md` and
`docs/display-lab-2026-09-28.md`.

**2026-09-29: the lane/rate mismatch theory is ruled out.** A boot-time DTB
limits the full DT's eDP link to exactly the panel's own DPCD maximum (2
lanes, 2.7 Gb/s — read fresh on this boot, matching the firmware's link).
It still goes dark, with the identical `phy poweron failed --> -110` the
display lab found inside the PHY driver's power-on sequence, before link
training even starts. Two independent code paths (the stock driver here,
the instrumented lab driver in lab run 3) now show the same failure, so the
cause is inside `phy_qcom_edp_phy_power_on_v8()`/PLL configuration in
`drivers/phy/qualcomm/phy-qcom-edp.c`, not anything the device tree
controls. See `docs/edp-2lane-test-run1-2026-09-29.md` and
`docs/display-lab-run3-2026-09-28.md`.

The table below is per subsystem. "Lab DT" is the display-lab device tree
(the full DT with the display disabled at boot, plus ADSP, CDSP and PMIC
GLink), verified live on 2026-09-28 on kernel `7.3.0-rc2-glymur-3`
(`docs/lab-boot-state-2026-09-28.md`). "Minimal DT" and "Full DT" are from
the first DT boots (`docs/device-tree-first-boot-2026-09-28.md`), where
"same" means the logs showed the same result. The dated entries after this
section are history, newest first. A later entry supersedes an earlier one.

**2026-09-29:** from kernel `-4`, the minimal DT is the lab configuration
(the full DT minus the native display), so the "Lab DT" column below
describes it. The "Minimal DT" column is the old minimal
(`docs/edp-phy-backport-2026-09-29.md`).

**2026-09-29: the eDP panel works.** Kernel `7.3.0-rc2-glymur-4` backports
Qualcomm's posted v8 eDP PHY programming-sequence fix
(`docs/edp-phy-backport-2026-09-29.md`). Booted on the **unmodified full
DTS** (still declaring 4 lanes up to 8.1 Gb/s as the ceiling): no `phy
poweron failed` anywhere in the log, link training succeeds on the first
attempt at 2 lanes/2.7 Gb/s (msm negotiates down to the panel's real DPCD
limit), the eDP-1 connector shows `status=connected enabled=enabled` at
1920x1200, and `/sys/class/backlight/dp_aux_backlight` gives live DP-AUX
backlight control. Same boot: battery/AC/USB-C power supplies, Bluetooth,
Wi-Fi, ADSP/CDSP all working; GPU still safely disabled (`no GPU device was
found`, `arm-smmu`/`gxclkctl` still `-110` as designed); no ALSA soundcard
yet. This is the first full-DT boot with native graphics. See
`docs/edp-display-working-2026-09-29.md`.

**From kernel `-11` (2026-09-30)** the proven configuration of the "GPU and
USB test" DT is the daily DT (`mahua-hp-omnibook-5-bf1xxx.dts`, "Ubuntu on
SSD"); items in test are in `-test.dts`, and the minimal DT is the
fallback without display and GPU (`docs/daily-device-tree-2026-09-30.md`).
The "Full DT" column below predates this and means the display-only full
DT; the notes column has the current state.

| Subsystem | Minimal DT | Full DT | Lab DT (verified live) | Notes |
|---|---|---|---|---|
| CPUs (12) | Working | Working | Working | |
| NVMe / root storage | Working | Working | Working | |
| Keyboard | Working | Working | Working | native DT `geni_i2c`/`hid-over-i2c`, no out-of-tree modules |
| Touchpad | Working | Working | Working | |
| Touchscreen | Enumerates | Enumerates | Enumerates | not interactively retested; one boot-time IRQ-without-data warning |
| Lid switch | Working | Working | Working | `gpio-keys` |
| Wi-Fi | Working | Working | Working (6 GHz, HE) | still on generic `ath12k` board data (`board_id 0xff`) |
| Bluetooth | Working | Working | Working (`hci0`, QCC2072) | runs on linux-firmware's ROM-1.1 pair; RF calibration file `ornbcscal11.*` missing. The corrected `install-firmware.sh` has not been run on this SSD: `/usr/lib/firmware/updates/qca/` still holds the old ROM-10 names |
| **Battery / AC (PMIC GLink)** | No (no `pmic-glink` node) | Node declared, no data seen in logs | **Working, but has hung at least once.** `qcom-battmgr-bat` reads capacity, voltage, power, energy (59.9 Wh full, 59.2 Wh design), 15 cycles, temperature; `qcom-battmgr-ac` reads online state; UPower sees it. **2026-09-30 (kernel `-7`):** every `qcom-battmgr-*` property failed with `-110` (timeout) continuously for 14+ minutes mid-session, with GNOME showing a false "0%" (a `NaN`-fallback display, not a real reading — every property failed identically and instantly, which a real depleting battery wouldn't do). ADSP/CDSP stayed `running`; UCSI, a different client on the same PMIC GLink transport, kept responding throughout. No PDR/servreg state-change was ever logged for the hung service. Looks like a firmware-side battery-manager service hang, not a Linux driver bug — no DT/kernel fix implicated. See `docs/battmgr-hang-2026-09-30.md` **Recurred on kernel `-11`, this time alongside a real kernel crash**: a genuine CPU exception (`SP/PC alignment exception`, garbage PC) hit a USB-C role-switch (`__dwc3_set_mode`/`xhci_plat_probe`) at 22:45:22; UCSI failed transiently in the following seconds and recovered on its own, battmgr failed in the same window and has not — same non-recovering pattern as before. Circumstantial timing link to the crash, not proven causal. **Kernel `-12`: reads cleanly again** (`18` percent, instant, no timeout), alongside the dwc3 crash fix — consistent with the timing link to that crash after all, though still not proven. See `docs/usb-dwc3-crash-2026-09-30.md` | newly confirmed. The SoCCP, ADSP and CDSP are up. `charge_now`/`charge_full` return no data (energy units only) |
| USB-C port controllers (UCSI) | No | Not seen | Two `ucsi-source-psy` power supplies register | the ports are not usable for data: no USB controller or PHY is enabled |
| **USB-C charging** | Not seen | **Fixed on kernel `-6`.** The unacknowledged-notification root cause (`pmic_glink_altmode` never sending `ALTMODE_PAN_ACK` for a port with no connector node) is patched (`upstream/qcom-next/0001`) and the DT now describes both connectors. Confirmed live: a ~5.5-minute `charging-watch.sh` run with repeated plug/unplug on both ports logged **zero** "undefined port" lines, and every plug/unplug now shows up immediately in sysfs and the firmware's own polled status, with the battery correctly tracking `Charging`/`Discharging`/`Not charging` through several cycles. `qcom-battmgr-ac`/`-usb` `ONLINE` still do not track the charger; use the battery and UCSI supplies. See `docs/usb-c-ports-2026-09-29.md`, `docs/usb-c-charging-2026-09-29.md` | Not checked | See `docs/usb-c-ports-2026-09-29.md` |
| RTC | Not working | Not seen | Not checked | |
| Thermal zones | Working (69) | Working | Working (70) | DT-native TSENS zones (per-core, GPU, NSP, camera, DDR, AOSS) |
| **Fan RPM / EC** | **Absent** | **Absent** | **Absent** | correction: an earlier version of this table listed live fan RPM under DT. That was wrong. The fan RPM and EC thermistors (`acpi_fan`, `acpitz`) came from the ACPI boot only; no DT node describes the EC (IC10), so there is no fan telemetry. The EC still runs the fan itself. **Kernel `-9`, first live test (2026-09-30):** `hp-omnibook-5-ec` binds cleanly on `i2c9`/`9-0076`. **Fan and thermistors: working** — `fan1 0 rpm` (idle) and four thermistor readings (35/36/36/31 °C), stable across 5 samples. **Keyboard backlight: write doesn't take, cause narrowed but not found** — all three levels set, backlight stayed visibly off every time (owner-confirmed). The flag theory is ruled out (`SBKT` sends no OS-control flag, and the driver matches it byte-for-byte); a live root test confirmed the write reaches the EC and is acknowledged (`HQEX_STATUS_DONE`, no timeout) with no visible effect; a search of every other sub-command under HP's "OS state flag" command found none that gate the backlight. Looks like a firmware quirk on this pre-release board, the same class as the charging/battery-manager flakiness seen elsewhere, not a driver bug. **Mute LEDs: real but not 1:1, and now explained** — `platform::micmute` (LED 9) correctly lights only F9; `platform::mute` (LED 8) lights *both* F6 and F9 together, matching HP's own `SMLS` method exactly (it always drives both LEDs' state in one call; Windows never addresses one alone) — this is HP's real design, not a driver bug. Nothing here is a hardware-safety concern. **Kernel `-10`, live test, confirmed (2026-09-30):** the backlight-timeout correction is proven, not just argued — set to `30s`, the backlight (turned on with F5) was off 45 s later; set to `always`, it was still on 45 s later. **The "LED 8 lights both" finding is disproven**: this boot started with `micmute` already on (owner confirmed: restarted from Windows, mic was muted there — the EC's LED state genuinely persists across reboots and OSes). With each LED commanded on alone, the owner saw exactly one key lit each time (`mute`→F6 only, `micmute`→F9 only) — **the two LEDs are independent**, as the driver originally assumed; `-9`'s "both" reading was residual state, not a coupling. New open item: the EC's hotkey event line (GPIO 66) produced **zero** events in a 30 s capture while F6/F9/F11/F5/Fn were pressed in order — only the generic keyboard HID interface reported anything (one ambiguous `KEY_MUTE`, one `LEFTCTRL+F17`). Also: a new harmless SPMI probe failure on bus-2 SID 11 (the deliberately-unlinked "identify only" slave). The USB-C repeater retest still hasn't happened — no device was plugged into either USB-C port on this boot. See `docs/ec-2026-09-30.md` **Kernel `-11` (staged):** the EC is in the daily DT without its event line; the test DT adds the line with the pull-up HP's `GpioInt` specifies (unset on `-10`, the likely reason for no events). New read-only `kbd_backlight_level`. SID 11 is no longer declared. See `docs/ec-2026-09-30.md` **Kernel `-13`, live test (2026-10-17):** `kbd_backlight_level` confirmed working — reads 2/1/0/2 as F5 is pressed through dim/off/bright, matching the owner's own answers each time. Backlight timeout (30s/always) and both mute LEDs (independent) re-confirmed, no regressions. The EC hotkey event line (GPIO 66) is still silent — zero events in a fresh 30 s capture with F6/F9/F11/F5/Fn pressed in order, same as `-10`; still unresolved, not a new regression. |
| CPU idle | Working (`WFI`, `cpu-sleep-0`) | Working | Working | no cluster idle yet |
| CPU frequency scaling | No | No | No | **Working on the GPU test DT (kernel `-5`)**: `arm,no-completion-irq` on `/firmware/scmi` (upstream SCMI polling fix) turns the old hard hang into a fallback-to-polling warning; `modprobe scmi-cpufreq` then gives two real policies, `policy0` (cpus 0-5) up to 3.42 GHz and `policy6` (cpus 6-11) up to 4.03 GHz, `driver=scmi`. Not yet carried by the full/minimal DTs. See `docs/gpu-bringup-run1-2026-09-29.md`. Still true elsewhere: **do not `modprobe scmi-cpufreq` without this fix** — it hangs the laptop hard (display-lab run 1, `docs/display-lab-run1-2026-09-28.md`) |
| USB-A / USB-C / UVC camera | No | No | No | All five `usb@` nodes and their PHYs are disabled in the full and minimal DTs: a regression against the ACPI boot. **Working on the "GPU and USB test" DT (kernel `-5`/`-6`)**: `usb_2` (host, USB-A), its M31 eUSB2 PHY and QMP combo PHY all bind, and the boot USB stick itself enumerates through the new internal controller at 5000 Mb/s (`lsusb -t`: `Driver=usb-storage, 5000M`) — no supplies, repeater or HP's `PHYC` tuning declared. First working USB on any DT boot. See `docs/usb-a-bringup-2026-09-29.md`. **USB-C, first live test (kernel `-6`):** connector 1 (`usb_1`, away from the hinge) works — `partner=yes`, `opmode=usb_power_delivery`, `data_role=host`, and a real USB 2.0 hub + mass-storage device enumerated and read data at 480 Mb/s (no repeater declared, as predicted). Connector 0 (`usb_0`, hinge side) shows `partner=yes`/PD but is unsettled: it came up in host mode, failed to enumerate a device three times (`error -71`), then the role switch settled on `device` — not yet retested with a known-good USB-C drive to isolate cause. See `docs/usb-c-ports-2026-09-29.md`. **Log review (2026-09-30, later):** port0 ending as `device` was the charger plugged into it (correct); the failing port0 device was low-speed and the working port1 device high-speed, so speed (eUSB2 repeater) is as likely as the port: swap-test pending. Each host-to-device role switch logs a kernel WARN (`kernfs: can not remove 'usb5'`, Type-C partner links). Charging through a hub left the laptop as USB device (no DR_Swap). USB-C SuperSpeed untested. **Swap test result (2026-09-30, kernel `-7`): a full/low-speed problem on all three host ports, not a port problem.** The same mouse failed identically on `usb_0`, `usb_1` and **USB-A** (`error -71`, escalating to `WARN: invalid context state for evaluate context command`) — including on USB-A, which has cleanly enumerated a SuperSpeed stick on every boot, and on `usb_1`, which enumerated that same stick on its SuperSpeed side *in the same boot*. High-speed (480 Mb/s) and SuperSpeed both work everywhere tried; full-speed and low-speed fail everywhere tried. Matches the predicted, deliberately-undeclared eUSB2 repeater gap (all three controllers share the `qcom-m31eusb2-phy` design; native eUSB2 without a repeater is typically HS-only). See `docs/usb-c-ports-2026-09-29.md`. **The UVC camera (2026-09-30): identified, not yet staged.** A real USB2 peripheral (`USB\VID_30C9&PID_00D9`, works on ACPI boot), on its own controller `usb_hs` (ACPI `QCOM0FEF`), fully described in HP's DSDT: memory range, 4 interrupts, one direct GPIO (pin 9), and a PEP D0 rail-vote table (S7F 1.2V, L15B 1.8V, LDO8_B 3.072V, L4H 1.2V, L2H 0.88V, L1F 0.904V) matching the same rail families already used for the working ports. Its PHY is the same `qcom,glymur-m31-eusb2-phy` family as `usb_0`/`usb_1`/`usb_2`, but it's the only one of the four with an extra GPIO in its ACPI resources — worth checking whether that's a repeater line the others lack, given today's full/low-speed finding. No DT change staged yet. See `docs/camera-usb-controller-2026-09-30.md`. **Kernel `-9`, booted and confirmed (2026-09-30):** the SMB2370 repeaters identify correctly on both USB-C ports (`parent PMIC subtype 0x5f v2.0`), and the camera enumerates fully — `30c9:00d9 HP True Vision FHD Camera` with **both RGB and IR** V4L2 device nodes (`/dev/video0`-`3`), the IR function previously only Windows-observed. Actual frame capture not yet tried (no `v4l2-ctl`/`ffmpeg` on this boot). Whether the repeater fix actually restores full/low-speed devices on USB-C is still unconfirmed live — needs the mouse replugged into a USB-C port to retest against the original failure. See `docs/eusb2-repeater-2026-09-30.md`, `docs/camera-usb-controller-2026-09-30.md`. **Kernel `-11`: a mouse worked once on `usb_1`, then a real kernel crash.** A wireless-receiver dongle enumerated cleanly on `usb_1` at boot, then ~13 s later a genuine CPU exception (`SP/PC alignment exception`, garbage PC) hit inside a dwc3 role-switch (`__dwc3_set_mode` → `xhci_plat_probe` → `fwnode_property_read_bool`) for that same controller. `usb_1` has had no bound `xhci-hcd` since, confirmed across three separate `check-usb.sh` runs afterward (`port1: partner=no`, every time); `usb_0`'s controller instance is still present but untested with an actual data device since. Traced to a genuine boot-time bug: `sysfs: cannot create duplicate filename .../software_node` for all three dwc3 controllers (`a600000`/`a800000`/`a000000`.usb), which also broke `pmic_glink`'s device-links to the Type-C PHYs — the likely source of the stale fwnode the crash dereferenced, though not proven beyond the circumstantial link. USB-A and the camera, on unaffected controllers, kept working throughout. **Confirmed deterministic, not a fluke**: rebooted, and within ~8 minutes the identical crash hit again, this time with an unambiguous mechanism — `refcount_t: underflow; use-after-free` tearing down an xhci device, then the next probe on that corrupted `software_node` reads a stale pointer that's actually leftover string data and faults. A reboot does not avoid this; it only resets the clock until the next role-switch cycle hits it. **Fixed in kernel `-12`**: same tests re-run, zero crash/refcount/duplicate-filename occurrences; both `usb_0` and `usb_1` completed a host-mode role-switch cleanly (the exact transition that crashed twice before); battery manager reads a real `18` with no timeout. GPU/Mesa and EC still fine. Root cause/fix not independently confirmed from this checkout's own commits, but the two previously-reliable crash triggers both now completing cleanly is a strong live signal. **Port-swap retest, same boot: crash fix holds, but full/low-speed enumeration is still broken.** Two more `check-usb.sh` runs with the charger and mouse swapped between the two USB-C ports produced zero crashes across four host-mode role-switches, confirming the fix holds under real plug/swap cycling. But the mouse receiver failed identically every time (`error -71`, `device descriptor read/64`) on both ports, the same signature as before the eUSB2 repeater work started — the repeaters still identify correctly but that doesn't fix low-speed signaling. The crash and the original full/low-speed enumeration bug are separate problems; only the crash is fixed. See `docs/usb-dwc3-crash-2026-09-30.md`. **Root cause (2026-09-30):** qcom-next's copy of a dwc3-qcom patch that upstream reverted on 2026-09-09 for this exact role-switch use-after-free (duplicate `software_node` warnings since at least `-10`); `-12` carries the upstream revert and its acked replacement (`backports/0015–0016`). **Kernel `-13`, first retest (2026-10-17), later corrected: looked fixed, wasn't.** Three `check-usb.sh` runs with a USB 2.0 hub plus a Dell wireless-receiver dongle swapped between the two USB-C ports showed the receiver enumerating cleanly — but behind the hub (`usb 4-1.2`), whose transaction translator supplied the full-speed part while the port itself only ever carried high speed. **Direct-to-port retest, same day: still broken.** With the same receiver plugged straight into each port in turn (no hub), both ports failed identically with the original `error -71` on `device descriptor read/64` — unchanged since `-8`. No crash either time; the `-12` dwc3 fix holds. The full/low-speed USB-C enumeration bug is confirmed still present. See `docs/usb-c-ports-2026-09-29.md`. |
| Native display | Firmware framebuffer | **Working on kernel `-4`/`-5`, but boot-to-boot flaky on the GPU/USB-A test DTs**: unmodified full DTS link trains at 2 lanes/2.7 Gb/s on the first attempt, `eDP-1 connected/enabled`, 1920x1200, DP-AUX backlight control live. Fixed by Qualcomm's posted v8 PHY programming-sequence backport (`docs/edp-phy-backport-2026-09-29.md`, confirmed `docs/edp-display-working-2026-09-29.md`). On kernel `-3`, DPU and DP bound but the panel stayed dark on `phy poweron failed --> -110`. **New (2026-09-29, GPU-and-USB-A test DT):** the identical DTB and kernel link-trained cleanly on one boot, then failed two reboots later with a *different* signature — `link training #2 ... failed. ret=-110` inside `msm_dp_ctrl_link_train_1_2` (PHY power-on succeeded; training itself timed out) — with the rest of the session (GPU, gdm, gnome-shell, keyboard) fully alive, just no connector to show it on. Not yet isolated whether this is specific to the USB-A addition or a general reboot-to-reboot marginal eDP behavior. See `docs/usb-a-bringup-2026-09-29.md` | Firmware framebuffer (display disabled on purpose) | The pre-backport root cause was inside `phy_qcom_edp_phy_power_on_v8()`/PLL configuration in `phy-qcom-edp.c`, not the DT: a boot-time test limited to the panel's own advertised maximum (2 lanes, 2.7 Gb/s) still failed identically. See `docs/display-lab-run3-2026-09-28.md`, `docs/edp-2lane-test-run1-2026-09-29.md` |
| GPU | Disabled | Disabled | Disabled | **Kernel-side working on the GPU test DT (kernel `-5`)**: Adreno X2-85 binds, GMU firmware loads (v5.2.38), no zap shader needed (`SECVID_TRUST_CNTL` instead, as on upstream Glymur boards), `devfreq` actively scales 310 MHz-1.35 GHz. Display stayed live on the same boot. **Userspace: real hardware acceleration confirmed with Mesa 26.2.3** (`/opt/mesa-glymur`, opt-in beside Ubuntu's 26.0.8, `docs/mesa-x2-85-2026-09-29.md`) — `mesa-glymur-run eglinfo -B -p gbm`/`-p surfaceless` and `vulkaninfo` all report the real `Adreno (TM) X2-85` device, `glmark2` scores 29, and devfreq genuinely ramps to 1.35 GHz under load. **GNOME's own compositor (gnome-shell) still shows "Software Rendering"**: the desktop-wide switch (`environment.d`) hasn't reached it in two attempts, for reasons not yet understood — a desktop-integration gap now, not a Mesa-support or kernel gap. The full and minimal DTs still keep the GPU block (GPU, GMU, gpucc, gxclkctl, SMMU) off by design **Desktop fix staged:** Mesa `26.2.3-2` (adds llvmpipe on LLVM 21) and `sudo mesa-glymur-run --system on`, which makes the dynamic linker prefer it for every process, gnome-shell included (`docs/mesa-x2-85-2026-09-29.md`). **2026-09-30, `-6` + Mesa `26.2.3-2` system-wide:** GNOME composites on the GPU (About: "Adreno X2-85"), but the screen is **corrupted** (noise bands, block garbage). The kernel's UBWC table, GMEM and slice handling match Qualcomm's KGSL; the 3-slice gen8 path in Mesa is the prime suspect. **`gpu-corruption-test.sh`'s first run isolates it to `sysmem` (GMEM tiling):** of `default`/`linear scanout`/`noubwc`/`nolrz`/`sysmem`/`noubwc+nolrz+sysmem`, only the two cases with `sysmem` were clean — linear scanout, `noubwc` and `nolrz` alone all stayed corrupted. Points specifically at Mesa's 3-slice GMEM/bin-layout tiling, not UBWC or LRZ. Workaround: `sudo mesa-glymur-run --system off`, or force `FD_MESA_DEBUG=sysmem`. See `docs/gpu-corruption-2026-09-30.md` **Root cause (2026-09-30, later):** msm reports 21 MB of GMEM (all 4 slices) but the part runs 3; KGSL reports 15.75 MB. Mesa placed tiles and CCU caches past real GMEM. Fixed in kernel `-7` (`upstream/qcom-next/0002`). **Confirmed exactly as predicted (2026-09-30, second `gpu-corruption-test.sh` run, still on `-6`):** `sysmem` and `FD_MESA_GMEM` set to the correct 15.75 MB (or less) both render clean; the kernel's own (wrong) 21 MB default is the only corrupted case. An over-estimate of GMEM causes the corruption; an under-estimate is safe. **Fixed and confirmed on kernel `-7` (2026-09-30, booted):** zero corruption, and the first boot in this whole investigation with zero `fd_pipe_new2`/`unsupported GPU id`/`VK_ERROR_INCOMPATIBLE_DRIVER`/software-fallback lines anywhere in the log. `gnome-shell`'s own process has the real Mesa mapped in (not just test programs via `mesa-glymur-run`). `glmark2` (GPU default, no overrides) scores **11570**, versus 29 on `-6`'s uncorrupted-looking-but-actually-corrupted default — a ~400× jump, since the low score was the GPU stumbling over out-of-range GMEM accesses on nearly every frame, not just visual noise. No GPU faults or hangs. **GPU bring-up on this laptop is done**: bound, firmware loaded, cpufreq scaling, real accelerated rendering, GNOME's own compositor using it, no corruption. See `docs/gpu-corruption-2026-09-30.md`. Still true: the full and minimal DTs keep the GPU block off by design; this is all on the GPU test DT only. **Correction (2026-09-30, review by Qualcomm):** Qualcomm describes Mahua's GPU as its own variant, the Adreno X2-85 (chip `0x44060000`, 3 slices, 15.75 MB GMEM), not a partial-slice X2-90; every Mahua board ran it with the X2-90 entry. The corruption was that entry's 21 MB of GMEM. Kernel `-11` carries Qualcomm's posted Mahua GPU series (`backports/0013–0014`), in every DT, and needs Mesa main (`26.3.0-devel-cec59b29`) for chip `0x44060030`. See `docs/mahua-gpu-2026-09-30.md`. |
| Audio | No | No | No | SoundWire/LPASS not wired yet |
| TPM | No | No | No | |
| Suspend | Untested (masked) | Untested (masked) | Untested (masked) | |

## History

**2026-09-28: first device-tree boots.** The minimal DT (firmware
framebuffer, no GPU/audio/USB) is the new working baseline, matching the
ACPI results with native DT drivers throughout. The full DT (adds the
eDP panel, SoCCP-attached ADSP/CDSP with HP's signed firmware) reached
userspace but the panel stayed dark on an eDP link-training failure at
the DP PHY — a different failure than the GPU-component issue the
09-28 review had already guarded against. See
`docs/device-tree-first-boot-2026-09-28.md`.

**2026-09-27: first boot of the qcom-next kernel on the SSD install.**
Input, the EC bus/thermal zones/fan, and CPU idle all work as they did
under stock Ubuntu, entirely from in-kernel drivers driven by the board
command line (no out-of-tree modules). Wi-Fi now fully associates (6 GHz,
HE, 160 MHz), beyond the previous scanning-only result. Still absent:
USB-C, native GPU, Bluetooth, audio, battery/AC/RTC, TPM, CPU frequency
scaling, suspend (untested). New issue found: `chrony`'s RTC poll against
`acpi-tad` retries without backoff, flooding the journal with ACPI
`GenericSerialBus`-handler errors (hundreds/sec) until PMIC GLink lands;
not yet fixed. The fan/thermal profile closely tracks the stock-Ubuntu
run. See `docs/qcom-next-first-boot-2026-09-27.md` and
`docs/fan-thermal-windows-2026-09-27.md`.

**2026-09-27: qcom-next boot kernel built; Ubuntu root on SSD partition 5 staged.**
`7.3.0-rc2-glymur` (layered series, board values on the command line) is built
and staged with an SSD installer and USB GRUB entries; not yet booted. A log
review added `systemd.tpm2_wait=0` (90 s TPM wait per boot) and found the RTC
behind PMIC GLink. See `docs/qcom-next-ssd-install-2026-09-27.md`.

**2026-09-26, late: lid events work** through a GpioInt-capable GED driver
(now `patches/kernel/upstream/qcom-next-acpi/0001`); the port to the qcom-next kernel is in progress. See
`docs/qcom-next-port-and-lid-2026-09-26.md`.

**2026-09-26, reboot with the `_OSC` override: CPU core idle and the EC
bus work.** `acpi_idle` uses per-core C1/C4; cluster states stay gated behind
`PEPI`. IC10 transfers over GPI DMA, and the ACPI thermal zones now read real
temperatures. See `docs/cpuidle-and-ec-bus-results-2026-09-26.md`.

**2026-09-26, live workstation: EC bus (IC10) GPI DMA test** (superseded:
IC10 bound after the next reboot, see the entry above). An ACPI GPI
DMA module bound `QGP1`, and its allocate commands completed through the
GPII interrupt. IC10 did not bind: the live image's `async_tx` claimed every
channel first, because the driver did not set `DMA_PRIVATE`. That is now
fixed; a retry needs a clean boot. See `docs/ec-gsi-live-test-2026-09-26.md`.

**2026-09-26, second input-test run: keyboard, touchpad, and touchscreen
work under Linux.** This is the stock Ubuntu `7.0.0-30-generic` live kernel
with no DTB, plus two out-of-tree ACPI modules. Wi-Fi scanning also works.
The EC bus (IC10) is in GPI DMA mode and was refused safely. See
`docs/acpi-input-results-run2-2026-09-26.md`.

**2026-09-26, first input-test run:**

- Wi-Fi scanned successfully with the HP board data.
- The ACPI GPIO module loaded.
- The I²C module oopsed on a NULL GENI wrapper, since fixed and restaged.

See `docs/acpi-input-results-2026-09-26.md`.

**Earlier 2026-09-26 update:** a repository audit
(`docs/repository-audit-2026-09-26.md`) corrected the I²C clock analysis
and replaced RFC patch 0001. A keyboard/touchpad test kit is now staged on
the installer USB as an optional GRUB entry, "Glymur ACPI keyboard/touchpad
test (RAM live)"; it was run twice later that day (see the input-test
entries above). It loads two out-of-tree modules
into the stock Ubuntu kernel:

- an ACPI TLMM GPIO driver with PDC pin translation;
- an ACPI GENI I²C driver derived from v7.0 that uses the firmware's `CLKD`
  timing.

Ubuntu's `i2c_hid_acpi` should then bind the keyboard and touchpad. The same
boot also probes the touchscreen and EC buses. See
`docs/acpi-input-test-2026-09-26.md`.

Battery and AC AML read PMIC-GLink fields through the ABD GenericSerialBus
region (`QCOM1045`), gated by the same `PMGK.LKUP` flag as USB-C. They do not
use the EC's I²C bus.

### Before the input work (superseded by the entries above)

Ubuntu 26.04.1 ARM64 booted through UEFI/ACPI on 2026-09-15 and 2026-09-25 without a supplied target DTB. The second automated capture confirmed `CONFIG_I2C_QCOM_GENI=m` and a loaded module, but five `QCOM0F10` controllers remained unbound; no I²C adapters or keyboard/touchpad input appeared. Linux started 12 CPUs and enumerated PCI4/WLAN, PCI5/NVMe, two xHCI controllers, the camera, and the right USB-A installer. See `docs/ubuntu-live-boot-results-2026-09-25.md`. An elevated Windows Day-0 metadata capture and ACPICA table capture were completed earlier. Qualcomm's preview validates a separate reference platform; see `docs/qualcomm-preview-review-2026-09-25.md` before applying its boot instructions here.

A September 26 RAM-live whole-system inventory completed all checkpoints and
powered off without keyboard input. It confirmed the desktop used `simpledrm`
without a GPU render node; a verified QCC2072 firmware retry reached firmware
startup but failed to find HP board data, leaving no Wi-Fi interface
(fixed the same day with the HP `board-2.bin`). The
private capture stays on the installer USB. Its live clock still reports July
27, so its directory timestamp is not the physical collection date.
See `docs/system-inventory-results-2026-09-26.md` for the sanitized findings.

Read-only checks on the same laptop's live Windows installation verified the
driver-to-ACPI-ID mapping for I²C, PMIC GLink, USB-C, and UCSI. Qualcomm's
Glymur GLink/UCSI implementation is currently matched through device tree,
whereas this HP boots through ACPI. The specific probe and firmware-state
gaps are recorded in `docs/qualcomm-acpi-gap-2026-09-25.md`; the reference
kernel and CRD DTB are not ready to boot on this HP.
An RFC guard for one missing-clock probe failure has passed an isolated
cross-compile, but it does not bind the HP I²C devices or enable input.
An independent RFC also balances runtime PM if I²C bus-rate setup fails;
it is likewise offline-only and adds no HP device ID. The HP's ACPI
clock, GENI wrapper, and `PEP0` power-state model remain unresolved.
The HP's `PEP0.BSRC` resource table identifies all five I²C engine clocks
with a numeric value of 19,200,000 and their TLMM pin pairs. Linux has no
validated ACPI path to apply those resource settings.
The live boot also waited for `dev-tpm0.device` and `dev-tpmrm0.device` after
reporting no TPM chip. Its TPM2 ACPI table uses vendor-reserved start method
9, and the captured ACPI namespace has no `MSFT0101` device for Linux's
standard CRB driver. These are two waits for one absent TPM, not evidence of
two independent service failures or an I²C regression. TPM support requires
separate investigation; do not clear or disable the Windows TPM to hide the
wait.
A separate inspection module now cross-builds against the captured Ubuntu
`7.0.0-30-generic` headers. It is default-off, registers no I²C adapter,
and was loaded in a separate live USB test on September 25. Both inspected
ACPI controllers (`I2C1` and `I2C5`) reported I²C protocol, enabled FIFO,
and a set master SE clock-enable bit. The collector completed; no adapter
or bus transfer was attempted. Clock/power transitions and interrupts remain
unproven. A separate read-only timing/status snapshot is built and staged as
an optional live USB boot entry and has now completed. Both devices had the
HP `CLKD` 400-kHz divider/SCL counter tuple `(2, 5, 12, 24)` at probe time,
with no active command and DMA disabled. This is not a measured bus rate or
successful transfer. That boot used `clk_ignore_unused pd_ignore_unused`; in ACPI mode no Linux clock or
power-domain provider binds, so those arguments were no-ops (see
`docs/repository-audit-2026-09-26.md`). See
`docs/qcom0f10-inspection.md`.
The first active FIFO transaction has an offline design in
`docs/i2c-fifo-probe-design.md`; no transfer-capable module or new boot entry
has been built or staged.
A separate draft ACPI GPIO match also cross-compiled; it remains unbooted.
Keyboard, touchpad, and touchscreen need both their I²C bus and `GIO0`
interrupt provider. Keyboard and touchpad additionally use PDC-encoded ACPI
GPIO numbers that the draft does not translate, so these patches do not
restore input even when considered together. The static ACPI mapping resolves
the keyboard's pin 704 to GPIO 67 and the touchpad's pin 896 to GPIO 3;
Linux still needs a correct runtime translation path. The read-only
`scripts/linux/analyze-acpi-pdc.py` checker reproduces those mappings from
the private DSDT and passes synthetic tests. An unbooted PDC-translation
RFC now cross-compiles after the GPIO match draft, but interrupt delivery
and I²C remain unvalidated; no new boot artifact was made.

| Subsystem | Status | Notes |
|---|---|---|
| boot | ACPI live boot confirmed | Ubuntu ARM64 reached userspace without a target DTB; collector completed |
| CPU | Linux observed | Snapdragon X2 Elite X2E84100; Ubuntu kernel initialized ACPI/PSCI |
| SMP | Linux booted 12 CPUs | Kernel log reports 12 processors activated; hotplug and long-run stability untested |
| timers | Linux clocksource active | ARM architected timer at 19.2 MHz and `arch_sys_counter` selected; accuracy and suspend behavior untested |
| NVMe | Linux enumerated | Samsung endpoint at PCI domain 5 (`0005:01:00.0`); namespace and partitions visible |
| internal display interface | Unknown | The live capture did not establish eDP versus another transport |
| OLED brightness | Unknown | |
| GPU | Native acceleration absent in tested boot | GNOME used `simpledrm` on `simple-framebuffer.0`; no `/dev/dri/renderD*` appeared. ACPI `QCOM0FF5` was unbound, although `msm` was loaded. Xwayland reported software fallback. |
| touchscreen | **Linux working (test modules)** | `ELAN2513` 0x10 on I2C9, GPIO 51; `hid-multitouch`; see `docs/acpi-input-results-run2-2026-09-26.md` |
| touchpad | **Linux working (test modules)** | `ELAN0189` 0x15 on I2C5, PDC pin 896 → GPIO 3; `hid-multitouch` |
| keyboard | **Linux working (test modules)** | `QTEC0001` 0x3A on I2C1, PDC pin 704 → GPIO 67; `i2c_hid_acpi` |
| keyboard backlight | **Works, but entirely outside Linux's view**: on/off and its auto-off timeout both function, but no `/sys/class/backlight` device, HP platform driver, or any control/status path exists for it. Confirms the EC/`HWMI` theory: it runs autonomously in firmware. See `docs/keyboard-hotkeys-2026-09-29.md` | Not a config change: `ACPI_WMI` is x86-only in qcom-next and `HP_WMI` needs an ACPI EC. The control path (EC or `HWMI`) is still open. See `docs/windows-evidence-plan-review-2026-09-27.md` |
| F6/F9 mute/mic-mute keys and their LEDs | Keycode raw-captured live: **F6 and F9 send the identical HID usage (Consumer/Mute, 0xC00E2), not distinct keys** — Linux cannot tell them apart. Neither LED is on the keyboard's own LED bitmap (only the 5 standard lock LEDs) | Likely EC- or codec-driven, neither present in any DT yet. See `docs/keyboard-hotkeys-2026-09-29.md` |
| Copilot key / other special Fn keys | Keycode raw-captured live: **arrive correctly** (e.g. Copilot = `Meta+Shift+F23`, a known OEM pattern for keys with no native Windows driver) | Nothing is bound to them in GNOME yet — a desktop-config gap, not a kernel/DT problem. See `docs/keyboard-hotkeys-2026-09-29.md` |
| Power key LED | Lights correctly (autonomous) | Suspend "breathing" behavior not tested — suspend is masked |
| function keys | Unknown | |
| lid switch | **Linux working (test modules)** | GED `LIGE` on GPIO 92 plus the EC bus; logind sees open/close. See `docs/qcom-next-port-and-lid-2026-09-26.md` |
| battery | Not exposed in tested Linux boot | Windows exposes charge and discharge data, but Linux had no `/sys/class/power_supply` device; UPower displayed no battery. |
| charging | Windows observed; Linux unknown | The charger powers and charges the laptop in Windows; Linux ACPI adapter `_PSR` previously failed because a GenericSerialBus handler was missing. |
| thermal sensors | **Linux working (test modules)** | Four `acpitz` zones read real temperatures once IC10 (EC) is on GPI DMA; see `docs/cpuidle-and-ec-bus-results-2026-09-26.md` |
| fan | **EC-controlled; responds under Linux** | `acpi_fan` `_FST` reads RPM over the EC bus: 2482 -> 4028 -> 2776 RPM in a load test (`docs/boot-log-battery-fan-review-2026-09-26.md`). Windows exposes no fan RPM; on the same EC thermistors (TZ31-34) Linux idles 3-8 °C warmer (no DVFS or cluster idle) and peaks similarly under load. See `docs/fan-thermal-windows-2026-09-27.md` |
| Right USB-A | USB 3 storage and USB 2 HID enumeration work | The installer used bus 3 at 5 Gbit/s; a Dell receiver bound to `usbhid` on bus 2 at 12 Mb/s. Mouse motion events remain unproven. See `docs/usb-input-isolation-test.md`. |
| USB-C port 1 | Timed storage hotplug not detected | Owner connected USB-C storage in the hinge-side port; no USB event or topology change appeared. Earlier installer boot from USB-C also failed. |
| USB-C port 2 | Timed storage hotplug not detected | Owner repeated the test in the other left port with the same result. Connector routing and cause remain unknown. |
| USB-C Power Delivery | No Linux Type-C device observed | ACPI `USBC000` reported `status=0`; `/sys/class/typec` and `/sys/class/usb_role` were empty. Negotiation was not tested. |
| USB-C DisplayPort Alt Mode | Unknown | No Type-C class device appeared; DisplayPort routing was not tested |
| Wi-Fi | **Working on the qcom-next SSD install** | Associates and passes traffic: 6 GHz, HE, 160 MHz (2026-09-27). Uses upstream `firmware-2.bin` plus the private HP `board-2.bin` entry for subsystem `103c:8ef3`, board 255, from `/lib/firmware/updates/`. See `docs/qcom-next-first-boot-2026-09-27.md` and the correction in `docs/windows-evidence-plan-review-2026-09-27.md`. Without that entry, no interface comes up (2026-09-26). |
| Bluetooth | No controller yet; path identified | `QCOM0F6B` (`BTH0`) is QCC2072 Bluetooth over a GENI UART: `UR15` (`QCOM0F16`, QUP_1_SE_6) with BT_EN on GPIO 116. `hci_qca` supports QCC2072. Missing: ACPI support in `qcom_geni_serial`, the 3 Mbaud clock question, and a BT_EN output. A read-only snapshot module is staged. See `docs/windows-evidence-plan-review-2026-09-27.md` |
| speakers | No ALSA soundcard in tested boot | Windows: SoundWire SDCA peripheral `MAN_0217`/`PART_0110` behind LPASS (ACX). LPASS/ADSP path. |
| headphone jack | Physical jack observed | Linux audio behavior untested |
| microphones | Not in Linux | Windows: SDCA "Microphone Array" on the same SoundWire peripheral as the speakers. LPASS/ADSP path. |
| RGB camera | Linux USB/UVC enumerated | HP True Vision FHD camera present and bound to `uvcvideo` |
| IR camera | Windows observed | HP IR camera present |
| CPU idle | **Core states working (DSDT override)** | `acpi_idle` C1/C4 after the `_OSC` fix; cluster/system states gated by `PEPI` |
| suspend | Unknown | |
| resume | Unknown | |
| RTC | Not available under ACPI | No `rtc0`. `\_SB.PRTC` (`ACPI000E`) reads and sets time through `\_SB.PMGK` (PMIC GLink), the same missing path as the battery. See `docs/qcom-next-ssd-install-2026-09-27.md` |
| TPM | Not exposed to Linux | TPM2 table present, but no `/dev/tpm0` or `/dev/tpmrm0` in captured boot; vendor-reserved start method 9 needs investigation. systemd waited 90 s per boot for it; the board command line sets `systemd.tpm2_wait=0` |
| ADSP | Unknown | |
| CDSP | Unknown | |
| NPU | Unknown | |
| firmware loading | Partial | QCC2072 Wi-Fi firmware and HP board data load. ADSP, CDSP and GPU firmware need the device-tree/remoteproc path and are untested. |
