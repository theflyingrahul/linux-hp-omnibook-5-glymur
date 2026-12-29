# Progress Log

The bring-up's dated log, newest first, moved here from the README on
2026-10-01 and otherwise unchanged. The current state of each subsystem is
in [`status.md`](status.md); the detailed evidence is in the dated notes in
this directory.

**2026-12-29: one device tree, with the USB-A repeater in it.** The chip at `0x6f` is a Diodes PI3EUSB1100 or 1101: its address and HP's register table fit the datasheet, and its reset is GPIO 8, as on Qualcomm's board. The tree describes it, and LDO7_B no longer has to stay on. The minimal, lab and probe trees are gone; the menu's fallback is now the last kernel and tree that started well. The headset test checks a suspect for the empty recordings. Not booted yet. See [`usb-a-repeater-test-2026-12-29.md`](usb-a-repeater-test-2026-12-29.md) and the [runbook](linux-runbook-2026-12-29.md).

**2026-12-28, follow-up: `0x6f` responds on HP I²C6.** The probe boot found a device at the address of the BIOS's generic USB-A repeater entry. The chip and reset wiring remain open. The normal `-39` boot boosted to about 4.74 GHz on one core, peaked at 89 °C under full load, and slept for 797 s at about 0.50 W with the NVMe LTR allowance at zero. The headset check needs a rerun after a fix to the ALSA monitor invocation. [USB-A probe](usb-a-receiver-2026-12-28.md#live-probe-result) · [Follow-up results](runbook-results-39-2026-12-27.md#follow-up-on-december-28) · [BIOS device-tree audit](device-tree-bios-audit-2026-12-28.md)

**2026-12-28, later: a receiver does not work directly in the USB-A port on `-39`.** So the LDO7_B test could not be run. It fails with the normal device tree too, while both USB-C ports take the receiver without an error. The likely root cause is old: no device tree has ever described this port's repeater. See [`usb-a-receiver-2026-12-28.md`](usb-a-receiver-2026-12-28.md).

**2026-12-28: the first whole night asleep.** `-39` slept 11 h 16 min in one piece at 0.41 W, 99.8 % of it in the deepest state, and only the lid ended it; before it was 0.63 to 0.72 W, Windows takes about 0.2 W on a good night. A sleep with everything plugged in brought all devices back. The headset plays, but left and right swap at random and every second recording is empty. See [`runbook-results-39-2026-12-27.md`](runbook-results-39-2026-12-27.md).

**2026-12-27, night: `-39` runs.** The audio DSP no longer runs out of buffers, both CPU clusters follow the speeds asked for, and the laptop slows down at 86 C and stays at 90 C or below. Boost is on now: 4.64 GHz with one busy core. The SSD reaches its deepest link state once a delay is set, which the next kernel should do. The headset's jack is noticed only while its codec is awake; the device tree lacks the wake-up interrupt. Open: headset sound, the long sleep, everything plugged in. See [`runbook-results-39-2026-12-27.md`](runbook-results-39-2026-12-27.md).

**2026-12-27, end of the day: `-39`'s device trees refreshed.** Before its first boot, the package got the short list of 9 reserved pins, and eight power rails that no longer stay on without a user, as tested on linux-next. Kernel and modules are unchanged. See [`kernel-39-2026-12-27.md`](kernel-39-2026-12-27.md).

**2026-12-27, later that night: the second upstream device tree runs on linux-next.** The six freed pins can be read, and the screen, SSD, Wi-Fi, charger, both USB-C ports and two sleeps on battery work without the nine always-on rails. A second boot let both USB-C ports sleep, so that nothing in Linux held LDO3_F, and the SSD and the picture stayed fine; LDO7_B is always on again for the USB-A port. Touch, the brightness keys, the GPU, the camera, sound and waking with the power key work there too. Open: USB 2 behind a hub in that port, for want of a hub. See [`board-v2-results-2026-12-27.md`](board-v2-results-2026-12-27.md).

**2026-12-27, late: the reserved pins, from HP's own firmware.** TrustZone's configuration in HP's BIOS file gives eight pins to other owners: 4, 5, 10, 11 and 44 to 47. The device trees now reserve only those and 65, the EC reset on the other HP laptops, not the 15 taken from other laptops. The six freed pins have not been read by Linux yet; `docs/linux-runbook-board-v2-2026-12-27.md` does that. See [`reserved-pins-2026-12-27.md`](reserved-pins-2026-12-27.md).

**2026-12-27, night: why the audio DSP stops, and kernel `-39` built.** A memory dump shows it: Linux leaves the DSP's message buffers behind each time PipeWire looks at a microphone without using it, and after 100 of them no command gets through. `-39` fixes that and brings a CPU speed driver that slows down when hot, the flag Windows sets for Wi-Fi's sleep, an upstream fix for a power leak on USB-C, and the headset's interrupts. Nothing of it has run yet (`docs/kernel-39-2026-12-27.md`, `docs/linux-runbook-39-2026-12-27.md`). A Fedora 45 live system and installer with the same kernel is prepared for an SD card (`docs/fedora-card-2026-12-27.md`).

**2026-12-27, evening: first half of the data for `-39`.** With the registers Windows uses, the highest request among a cluster's busy cores sets its speed. With all cores busy the fast cluster stops at 4.06 GHz, and the laptop reached 91 C in half a minute, so a driver needs its own heat limit. Idle takes 2.9 W with Wi-Fi, 1.9 W without. The audio DSP did not stall in 420 rounds with the headphone and microphone streams; a recorder now waits for it in everyday use. Open: the long sleep and the sleep with everything plugged in. `docs/collect-39-results-2026-12-27.md`.

**2026-12-27, later: `-38` tested, and what the next kernel still needs.** Five real sleeps came back, programs run again after 0.9 s, and the wake every 5 s asleep is gone; HDMI sound and the video encoder work, and Windows' registers set the CPU's speed. Open: the audio DSP can stop answering, Wi-Fi ended one sleep, the headset's jack is not reported (`docs/runbook-results-38-2026-12-27.md`). Read since: Windows sets a flag for Wi-Fi's sleep that Linux does not, and `-38` lacks an upstream fix for a power leak in the USB-C charger chip (`docs/kernel-38-causes-2026-12-27.md`). One script collects the rest on Linux: `docs/linux-runbook-39-prep-2026-12-27.md`.

**2026-12-27: `-37` tested, Windows' drivers read, `-38` built.** The short list of reserved pins, the touchpad rule and the video encoder pass on `-37`, and five real sleeps came back, one of them 8 minutes long. But waking takes 4 to 7 s, a sleep costs 0.6 W where Windows needs 0.2 W, and the CPU does not follow Linux's speeds. From the Windows drivers and the EC's firmware: Windows tells the charger firmware about standby and Linux did not; the Wi-Fi firmware stays up in sleep; the EC only takes a held key while asleep; the CPU's speed goes through other registers. `-38` has one device tree, sound over HDMI, a headset in the sound profile and 20 patches; nothing of it has run yet. Notes: `docs/windows-answers-2026-12-27.md`, `docs/kernel-38-review-2026-12-27.md`, `docs/linux-runbook-38-2026-12-27.md`, `docs/upstream-check-2026-12-27.md`.

**2026-12-26, night: kernel `-37` built, not booted.** (`7.4.0-glymur-37`, package sha256 `e12b4469…`.) A dead audio DSP costs the sound and no longer the desktop; a failed Wi-Fi start in resume is repeated after 1 s; a headset no longer refuses sleep; the video encoder gets its larger buffer without an option; the lid change is in every device tree. Checked first against the newest posted patches, HP's video firmware and Windows' driver: qcom-next's early version of a SoundWire sleep patch most likely made the speakers silent and is replaced by v4. The EC's failed first transfer after a sleep is the EC waking up, not our driver. Notes: `docs/kernel-37-review-2026-12-26.md`; steps: `docs/linux-runbook-37-2026-12-26.md`.

**2026-12-26: `-36` sleeps, and the video encoder works.** Ten of ten real sleeps on battery and four of four on the charger came back, with no self-wake. H.264 and HEVC encode in hardware up to 4K. But the audio DSP stopped answering once in about 180 rounds and froze the laptop; Wi-Fi's first start after a sleep often fails; a headset is not seen when pulled out; and even reading the crypto engine's key manager hangs the laptop. Notes: `docs/runbook-results-36-2026-12-26.md`, `docs/video-encoder-works-2026-12-26.md`.

**2026-12-26: a GPU monitor for the kit.** [adrenotop](https://github.com/theflyingrahul/adrenotop) 0.1.0, our changed nvtop, shows the Adreno's load, clock, temperature, power and memory, and the programs that use it. `scripts/linux/build-adrenotop.sh` builds it, `install-from-usb.sh` installs it, and `check-adrenotop.py` compares it with the kernel's own counters. Its tests and the check pass on ARM64 with a made-up GPU; it has not run on the laptop yet. Power is shown with `sudo` only.

**2026-12-25, after `-36` was staged: cursor jumps while typing, and the suspend test.** The jumps are most likely palms tapping on the touchpad: libinput 1.31.3 does not know that an I²C keyboard is built in, so it does not ignore the touchpad while typing. The December 15 note had this wrong. The installer now adds the missing rule; not tested on the laptop yet. `check-suspend.sh` names the step at which a sleep was refused, and a driver only if one was involved, and waits while systemd tries again. No result of `-36` yet. Notes: `docs/camera-shutter-presence-2026-12-15.md`.

**2026-12-25, last: kernel `-36` built and staged, audio and pins.** (`7.4.0-glymur-36`, package sha256 `0a61a04b…`.) It replaces `-35`. New in the test device tree: the first step of speaker protection (Qualcomm's posted patches, with the amplifiers' feedback running and the volume cap kept), the missing parts of headset plug detection, and the lid change. The list of 224 reserved pins, which no other laptop needs, gets a short version of 15 in a device tree of its own, because a protected pin that the others do not have could stop the boot. The EC driver is corrected. Not booted. Steps: `docs/linux-runbook-36-2026-12-25.md`.

**2026-12-25, late night: HP's EC firmware and Windows' Wi-Fi driver read.** The EC's firmware is in HP's BIOS file and can be read. From it: the keyboard backlight's level cannot be set from outside, except to full; our driver's standby messages are right; two of its comments and one register are not. Windows keeps the Wi-Fi chip running in sleep, where Linux loads its firmware again each time. `backports/0131` goes on when the chip's "ready" message is missing and logs why a start failed. The test device tree keeps the lid's trigger as HP has it, which may stop the wake-ups with the lid open. Windows uses the same sleep states as Linux. All compiled, none of it booted. Notes: `docs/windows-firmware-study-2026-12-25.md`.

**2026-12-25, night: why the video encoder fails, most likely.** HP's video firmware sets the encoder up for two cores and cuts a working buffer into pieces for both; Linux gives the size for one, and the firmware gives up without a message. Qualcomm's own driver has a larger size for this generation. `glymur-bringup/0012` allows it to be tried on the next kernel; whether the encoder then uses the second core, which has no power, is open. Notes: `docs/video-encoder-arp-2026-12-25.md`. Also: the NPU library is built from FastRPC's newest source with a script in the repository (`scripts/linux/build-fastrpc-npu.sh`), not run yet; and the wrapped-key test used the crypto engine of a storage block that this laptop does not use (`docs/hardware-wrapped-keys-hang-2026-12-25.md`).

**2026-12-25, evening: kernel `-35` built, not staged or booted.** It carries the two fixes below and writes the kernel log to 2 MiB of RAM as well, for the freeze in suspend that leaves nothing on disk. That log may not survive holding the power button, and the firmware may clear RAM after a reset; the test shows both. One command tests it, `test-35.sh`: `docs/linux-runbook-35-2026-12-25.md`.

**2026-12-25, later: two fixes for `-35`, compiled, not booted.** Wi-Fi probably stayed dead after a retried resume because our own patch resets the chip a second time without writing its QRTR node ID again; `backports/0130` does. The DisplayPort driver leaked power references in three ways, not one, which kept the controller and its interrupts on after an unplug; `upstream/qcom-next/0016` holds exactly one. Notes: `docs/runbook-results-34-suspend-2026-12-25.md`, `docs/displayport-interrupt-storm-2026-12-25.md`.

**2026-12-25: the first real NPU test is ready, and the open hardware is listed again.** llama.cpp's Hexagon backend needs neither Qualcomm's AI Runtime nor a new kernel; it is built for v81 and added to `-34`'s kit as the last step of `test-34.sh`, with a small language model (Qwen3 0.6B) to compare the NPU with the CPU, and a tiny module of our own (`scripts/linux/glymur-npu-probe/`) as a second opinion. Not run on the laptop yet. A check of all enabled devices in `-34`'s device tree found none without a driver, and found battery current sensors that nobody had looked at; `check-devices.sh` records what binds on the next boot. What is still open, kernel and userspace: `docs/hardware-gaps-2026-12-25.md`.

**2026-12-25: the suspend logs read again.** On `-26`, `-31` and `-33` every sleep with the lid open ended by itself after 1 to 2 s, on the lid line, with nobody at the lid; the notes had called these "woken by hand". With the lid closed it stays asleep. The freezes on battery may be the same Wi-Fi wait as on `-33`; the notes had ruled that out without evidence. `check-suspend.sh` now catches a sleep that ends early, tries again with the lid's wake-up off, and keeps suspend enabled only after 10 minutes on battery pass. F11 is confirmed as a keyboard key without an EC event. Notes: `docs/suspend-review-2026-12-25.md`.

**2026-12-24, late: one command tests `-34`.** `test-34.sh` runs what is left on each boot, judges it without asking and says what to boot next. It covers only what changed since `-33`; five of the nine suspend rounds need nobody (`pm_test` at `platform`). Not run on the laptop yet. Steps: `docs/linux-runbook-34-2026-12-24.md`.

**2026-12-24, late: the TPM does not seem to need Windows for its storage.** A trace on Windows shows nine TPM commands that ask the driver for no file or RPMB access, and the secure world's files on C: are too old to hold the TPM's state. The message format was read from Windows' driver, and a read-only test for `-34` is built and staged (`check-tpm-read.sh`), not run. Notes: `docs/tpm-2026-12-24.md`.

**2026-12-25: unplugging a USB-C hub with a monitor cripples one CPU core.** The DisplayPort interrupt then fires about 70,000 times a second on CPU 0 until, probably, the next restart. Seen once. The driver probably leaks a power reference when it checks for a monitor, so the controller stays on with its interrupts enabled; a change is proposed, not built (`docs/displayport-interrupt-storm-2026-12-25.md`). Logs of the day, reports on audio, GPU, power and suspend, and the questions for the Windows side: `captures/2026-12-25-k34/README.md`.

**2026-12-25: a language model runs on the NPU.** A small module of our own runs on it and its vector results equal the CPU's. llama.cpp hangs with Ubuntu's FastRPC library because of a queue mode in the DSP firmware; with a patched private copy its operations match the CPU, and Qwen3 0.6B reads about 7 to 9 times as fast as on the CPU and writes at about the same speed (an earlier version of this note said 100 and 8 times; an interrupt storm had slowed the CPU). One setting makes it as accurate as the CPU. Notes: `docs/npu-first-work-2026-12-25.md`.

**2026-12-25: `-34`'s other tests.** Display, Wi-Fi before suspend, battery, EC and the function keys pass. The TPM test stopped after its first stage by a fault of the script: the lookup of `qcom.tz.tpm` had answered 0, nothing else was sent. Windows has to be started before it is repeated.

**2026-12-25: `-34` fails the suspend test.** Wi-Fi's firmware did not start on 2 of 7 resumes, and our recovery patches did not bring it back; one resume took 27 s. The third sleep froze the laptop. Suspend stays masked. Notes: `docs/runbook-results-34-suspend-2026-12-25.md`.

**2026-12-25: hardware video decoding works for the first time.** On `-34` with the test device tree, H.264, HEVC, VP9 and AV1 decode up to 4K, the last three also in 10-bit, with every frame identical to software. The driver names another core only while a port starts, which gets past the firmware's check. Encoding still fails, and daily use needs a kernel change. Notes: `docs/video-late-core-2026-12-25.md`.

**2026-12-25: the wrapped-key test hangs the laptop.** The firmware call that should make a key most likely never returns. No key was made, and `test-34.sh` no longer repeats the step. The display, Wi-Fi, EC and suspend tests of `-34` have not run yet. Notes: `docs/hardware-wrapped-keys-hang-2026-12-25.md`.

**2026-12-24, late: a test of hardware-wrapped keys.** The firmware reports that it can make keys that only the chip can open. `check-hwkey.sh` with a small module for `-34` tests this with a throwaway key: same secret after a restart and a power-off, tampered copies refused. Staged, not run. It does not touch the TPM. Notes: `docs/hardware-wrapped-keys-2026-12-24.md`.

**2026-12-24, night: why hardware video fails.** The Windows driver, a trace of it at work and HP's video firmware were compared with the Linux driver. Windows decodes on the first video core with the same core number and power switch as Linux. The firmware takes bit 27 of this chip's fuse word for "first core disabled" and refuses that core, but only on the command path Linux uses. The second core, which it accepts, has no power, so those trials hung. The question went to Qualcomm's Mahua series on the list. Meanwhile `-34` carries an experiment: the check runs when the core number is set and when a stream starts, but not for each frame, so the driver can show the firmware the other core only for the start (`check-video.sh --late-core`, not run yet). Notes: `docs/video-iris-firmware-2026-12-24.md`.

**2026-12-24, night: kernel `-34`, for Wi-Fi after a resume.** The Wi-Fi driver now waits at most about 10 s for its firmware in resume instead of 114 s, then recovers in the background instead of staying down until a reboot, and logs the chip's state (`backports/0128`, ours, on top of four posted patches). Three mainline fixes for the same path come with it. One of them stops the PCIe driver from turning link power saving on before the card is restored; `ath12k` needs it off to start its firmware, so it may be the cause, which is not proven. qcom-next moved to `8f886faff6c7`, and the panel's PHY patch was placed again by hand. The EC driver's v3 got its last fixes before it is sent upstream (F11 dropped, read errors reported). Built without errors and staged, not booted. No fix was found for the boot stick dropping off USB after a resume. Notes: `docs/upstream-check-2026-12-24.md`; tests: `docs/linux-runbook-34-2026-12-24.md`.

**2026-12-24, evening: `-33` suspend.** Four s2idle cycles came back, and the SoC reached CX, AOSS and DDR sleep for 165 of 231 s with the lid closed on AC. In the third cycle the Wi-Fi firmware did not start on resume. The laptop looked frozen for about 114 s, but it was awake, waiting out `ath12k`'s 90 s and 20 s timeouts; Wi-Fi stayed down afterwards. `patches/kernel/drafts/0120` shortens the wait and retries, not compiled or tested yet. The long cycle on battery, which froze on `-21`, `-26` and `-31`, was skipped. An accidental fifth suspend waited the 20 s for Wi-Fi again, and the boot stick has been dropping off USB since the fourth resume. Notes: `docs/runbook-results-33-2026-12-24.md`.

**2026-12-24: `-33` on the daily tree.** The panel now starts at 24 bits per pixel (`backports/0116`) and stays there after a blank and wake. The speakers held through 100 of 100 opens after a bus suspend, including after text-console switches, with no bus clash or parity error in the boot; `-31` clashed at session start on most boots, so the SoundWire clock-stop fix (`backports/0115`) looks like the cure. All five GPU thermal zones now throttle, glmark2 scores 14505, the external monitor works on the left port, a USB-C receiver attached at boot works, and a pause in playback no longer leaves a DSP error. The headset bus logs the new fix's `link failed to disconnect` at its suspends. The owner found the picture, the EC keys and the sound after a pause fine. Suspend is still to test. Notes: `docs/runbook-results-33-2026-12-24.md`.

**2026-12-23: kernel `-33`, final 7.4 and four more fixes.** An upstream check a day after `-32` found that the panel has been starting at 6 bits per colour: the display driver picks the colour depth before it has read what the link can carry. Our logs of 2026-09-29 show the drop from 24 to 18 bits per pixel, though the link has room for 24. The mainline fix is `backports/0116`. Also new: throttling for three Mahua GPU thermal zones that only had a shutdown trip (posted), a mainline fix for the audio DSP hanging after a pause, and a posted fix for a speaker driver crash on unbind. qcom-next is on final Linux 7.4 (`36a13cf6e949`). `-33` replaces `-32`, which was never booted. Built (package sha256 `afaae8e1…`) and staged on the boot stick, not booted. Notes: `docs/upstream-check-2026-12-23.md`; tests: `docs/linux-runbook-33-2026-12-23.md`.

**2026-12-22, later: why the linux-next test was dark, and `-n3`.** Preparing the board device tree for posting showed that `-n1` could not have worked. The SSD's PCIe link takes its supplies from RPMh regulators whose driver was a module; the daily kernels load it from `/boot/initrd-glymur`, but the linux-next entry has no initramfs, so that kernel most likely never reached the root file system. linux-next also lacks the eDP PHY fix this panel needs. `-n3` (`next-20261221`) builds the regulator driver in and adds Bjorn Andersson's reviewed v2 of the PHY fix and the PDC lid fix. The board series passes `dtbs_check` on it. Before posting it still needs a successful `-n3` boot, and a short, commented list of reserved GPIOs like the other boards'. Built and staged on the boot stick, not booted. Runbook: `docs/linux-runbook-next-2026-12-22.md`.

**2026-12-22: upstream check and kernel `-32`.** Linux 7.4 is out and qcom-next moved to 7.4-rc7 (`04b1f42c4d2d`), with Mahua's own GPU OPP table, Glymur USB3 PHY values and USB repeater and suspend changes. Six backports are in it; the rest of the series applies with one small rework (the repeater's PMIC check). The find of the day is a posted SoundWire fix by Luke Macken for the same speaker fault on the Mahua ThinkPad T14s: the driver gates the bus clock before the link has stopped. It is `backports/0115`, the one new fix in `-32`; a recovery series and a WCD9378 jack-detection series wait for later builds so the result stays readable. `-32` is also the first qcom-next kernel with the EC driver's v3 and the lowercase firmware paths. A new `check-speaker-cycle.sh` opens the speakers after each bus suspend and counts clashes, for `-31` against `-32`. Built (package sha256 `e85380cc…`) and staged on the boot stick, not booted. Notes: `docs/upstream-check-2026-12-22.md`; tests: `docs/linux-runbook-32-2026-12-22.md`.

**2026-12-17, late afternoon: `-31` test tree, suspend and pstore.** The speaker clashes follow the audio stack (session start, console switch, test tones, GNOME's USB plug sounds), not USB-C itself. The headset and Iris are unchanged. Suspend came back from every short cycle and from 3 minutes on AC with real CX and DDR sleep, but froze again in the 10-minute drain on battery. A deliberate crash left no EFI pstore record: the QSEECOM variable service cannot write from a panic, so `-n2` relies on its new EFI console instead. The boot stick failed on a second test-tree boot. `check-suspend.sh` no longer asks what cannot be seen with the lid closed (`docs/runbook-results-31-2026-12-17.md`).

**2026-12-17, afternoon: `-31` on the daily tree, and the linux-next test.** The battery is back (`present=1`; UPower and GNOME show it) and follows the charger on either USB-C port. The clock, GPU, speakers, the external monitor on both USB-C ports, USB-C devices in both ports and USB-A (20 of 20 at SuperSpeed) pass. Slowing the memory-latency polling to 1000 ms saved power in all three A/B cycles, about 0.5 W once drift settles. GNOME's "Maximise charge" leaves charging paused: the driver turns "no limit" into "resume below 50%", which the firmware keeps across reboots (`docs/charge-limit-2026-12-17.md`). Short taps of the power key never reach the PMIC. On a second boot the speakers dropped off the SoundWire bus after bus faults that each came within 2 s of a USB-C plug event, a lead for the old clash problem. The linux-next kernel gave a black screen and no journal: linux-next dropped `SYSFB_SIMPLEFB` and the config has no `DRM_EFIDRM`, so it had no console; `-n2` needs it (`docs/runbook-results-31-2026-12-17.md`).

**2026-12-17, early morning: EC v2 sent, its review, and the upstream device-tree test kit.** The owner sent the HP EC series v2. Within hours the kernel's automated reviewer (sashiko) found six issues in the driver, all confirmed against the kernel source. One is serious: the event line is edge-triggered and stays asserted until the event is cleared, so an event pending at probe or resume would block every later one. A review of our own added one more (the EC's display-off and standby flags were never cleared after a failed suspend). All six are fixed in a v3 branch and in `upstream/qcom-next/0005`. The board series had only ever passed `dtbs_check`, so a one-boot test kit is staged: linux-next `next-20261216` with the board series (its DTS now with the PMK8850 RTC and DisplayPort, the EliteBook X G2q way), EC v3 and the EC node, in a separate `vmlinuz-next` slot with its own boot entry. HP's firmware moves to `qcom/glymur/hp/` as the upstream DTS names it. Runbook: `docs/linux-runbook-next-2026-12-17.md`.

**2026-12-17, later that night: kernel `-31`, the battery presence query reverted.** Windows, on the same battery firmware, reads the battery as present through HP's ACPI bridge, while Linux's `BATT_PRESENT` query gets "no battery" as a successful answer. Mainline and linux-next never send that query: they mark the battery present once its information reply arrives. So `-31` reverts qcom-next's FROMLIST patch (`upstream/qcom-next/0015`) and archives `-30`'s check. Why `-27` got a 1 from the same query is not known. Also: linux-next's stable lock fix for the battery manager's notification request (`backports/0114`), and `check-memlat-power.sh` for a longer A/B of the memory-latency polling. Built (package sha256 `172bd5c3…`) and staged. Tests: `docs/linux-runbook-31-2026-12-17.md`.

**2026-12-17, night: `-30` on the test tree.** The battery still reads `present=0`, and the raw reply shows why `-30`'s fix did not help: `value 0 result 0`, a successful answer that there is no battery. The next lead is Windows' route through the ADSP's ACPI bridge. `check-rtc.sh --set` works without `hwclock`. Slowing the memory-latency polling from 2 ms to 1000 ms cuts the CPUCP interrupts from about 2,580 to 9 a second; the power difference is at most about 0.36 W and not yet separated from drift. The daily tree, the external monitor, USB-C, the power key, charging and the speakers still need the owner (`docs/runbook-results-30-2026-12-17.md`).

**2026-12-17, later: `-29` on the test tree, and kernel `-30`.** The clock works from power-on for the first time: `rtc0` read the time 19 s fast after 25 days, and USB-A held SuperSpeed 20 of 20 times with HP's values (`docs/runbook-results-29-2026-12-17.md`). The battery still read `present=0` without the ACPI-bridge request. The likely cause is qcom-next's FROMLIST "stop faking battery presence on Glymur & X1E80100" (`32b50e1d34a9`), in every base since `-27`. It asks the firmware for `BATT_PRESENT` and takes the reply's value without checking its result word, which every other property reply checks: `-27` read 1 and `-28` and `-29` read 0 with identical code. `-30` adds a fix that checks it (`upstream/qcom-next/0014`) and a debug line with the raw reply.

The CPUCP mailbox's 2,555 interrupts a second are not a fault. They are SCMI replies to qcom-next's memory-latency devfreq driver, which reads 10 CPUCP monitors every 2 ms only to report the votes the CPUCP already made. The runbook measures what that costs.

Also in `-30`: two stable SoundWire fixes from linux-next, because Glymur's unset port offsets (`0xff`) were written into the port registers; and `check-rtc.sh --set` without `hwclock`. Built (package sha256 `ed2fb5b5…`) and staged. Tests: `docs/linux-runbook-30-2026-12-17.md`.

**2026-12-17: the three Sensors devices, traced.** The owner asked what Windows' "Human Presence Sensor" and two "All-Ways Aware Sensor Platform" devices are. All three are software endpoints:
- **Presence sensor** (`QCOM0FF8`): a wrapper that waits for Qualcomm's always-on camera vision service (`QCOM0FEC`). That device depends on the CRD's MIPI camera devices, which HP's DSDT switches off (`_STA` 0); the cameras here are USB.
- **Platform devices** (`QCOM0693` in the lid, `QCOM0694` in the base): the Windows ends of the ADSP's sensor core. HP installs Qualcomm's `nosensor` registry, which has no physical sensor driver and an empty interrupt table.

Windows' sensor API returns no sensor of any type and no sensor interfaces. Nothing to enable on Linux (`docs/sensors-2026-12-17.md`).

**2026-12-16, later: kernel `-29` prepared, the clock as HP's EliteBook X G2q reads it.** The owner asked why the clock took the ACPI route, and pointed at other HP device trees. The EliteBook X G2q (Glymur) and Qualcomm's QCB use the PMK8850 RTC with `qcom,uefi-rtc-info`: the counter plus an offset in Qualcomm's `RTCInfo` UEFI variable. `-17` and `-23` had ruled that out only because HP's firmware never created the variable here, and `rtc-pm8xxx` does not create it. Three facts now make it work:
- the counter keeps counting through reboots, power-offs and Windows (`-26`);
- UEFI writes have been allowed since `-20`;
- Windows' `qcpmicapps8480.sys` computes the time the same way, but ignores `RTCInfo` unless its byte 6 is set.

So `-29`'s installer creates `RTCInfo` once with the offset measured on `-26`, and the daily tree carries the EliteBook's node as `rtc0`. Linux keeps its offset in UTC, and Windows keeps its own in the ADSP, so neither moves the other's clock. The ACPI-bridge request (`glymur-bringup/0007`) is archived and `rtc-qcom-glink` is off, which also tests whether the bridge request broke the battery (`docs/rtc-2026-12-16.md`).

Also in `-29`:
- **Base:** qcom-next's snapshot of 2026-12-16 (`e5860b907829`). Only the RPMh regulator code changed.
- **DisplayPort:** in the daily tree, as `-28`'s A/V tree ran it.
- **SCMI:** polling is back in the test tree.
- **CPUCP mailbox:** a debug patch (`glymur-bringup/0008`) and a boot-report count for its interrupt rate.

Built on 2026-12-17 (package sha256 `0c827a95…`) and staged.

Before the build, the device trees changed again. HP's USB-A PHY values (20 of 20 on `-23` and `-27`) moved into the daily tree. The A/V tree merged into the test tree, which now adds only the headset codec and Iris. The `i2c5` scan, which found nothing, is gone, and the stick's A/V GRUB entry is removed. A sensor inventory found nothing else to enable: there are no presence or motion sensors behind Windows' sensor devices, and the shutter already works over UVC. Windows' quick walk-away "lock" is the 3-minute idle screen-off (Modern Standby), whose wake shows the lock-screen picture but needs no sign-in here. With the camera shutter closed, a key went straight to the desktop, so it was neither Windows Hello nor Dynamic Lock (`docs/windows-lock-2026-12-17.md`). Tests: `docs/linux-runbook-29-2026-12-16.md`.

**2026-12-16: kernel `-28` on the test tree, worse than `-27` in two ways.** The battery manager now answers `present`=0, so GNOME shows no battery. Its drivers are unchanged from `-27`, which points to `-28`'s new ACPI-bridge clock request. That request got a reply, but not the time (`-5`), so the clock is still wrong. SCMI without polling fails again even with `scmi-cpufreq` built in. The fixed `check-scmi-raw.sh` shows the CPUCP never rings the doorbell for performance-protocol replies, so polling stays. The boot stick booted from behind a USB-C hub for the first time. The HDMI monitor on that hub can't work on this tree, and the headset storm came from a plugged headset. Then **the first working external display**: on the A/V tree, the monitor on the hub's HDMI came up on either USB-C port (`DP-1`, `DP-2`), with no error or hang. The battery reads `present`=0 on that tree too. Next: the daily tree with `rtc_qcom_glink` blocked for one boot. Results: `docs/runbook-results-28-2026-12-16.md`.

**2026-12-15, later: pstore, `grub-install` and fwupd back to Ubuntu's defaults.** The owner allowed `grub-install` and fwupd ahead of a regular Fedora install, and EFI pstore because upstream and Ubuntu enable it by default (`EFI_VARS_PSTORE_DEFAULT_DISABLE` defaults to `n`; Ubuntu's 7.0 kernel builds `efi_pstore` as a module, and `systemd-pstore` archives each crash log and deletes its variable at the next boot). The `-28` kit's `install-from-usb.sh` makes four changes; nothing is installed or flashed:
- turns EFI pstore on with a modprobe option, since `-28` still builds it default-off; from `-29` the kernel builds it default-on;
- removes the `grub-install` diversion;
- releases the hold on the grub and shim packages;
- unmasks fwupd.

Ubuntu's grub and shim packages run `grub-install` only if GRUB was installed before (`/boot/grub/arm64-efi/core.efi`), so upgrades still leave the SSD's EFI partition alone. `install-ssd-root.sh` no longer sets these blocks on a new install. One open question: whether a write at crash time works through the TrustZone variable service. `uefisecapp` has no non-blocking `SetVariable`, so `efi_pstore` falls back to the blocking call. Runbook `-28` section D tests it.

**2026-12-15, late: kernel `-28`, the clock read as Windows reads it** (`7.4.0-rc5-glymur-28`, package sha256 `480695b1…`, built on the cross-build host). The owner asked for a real clock fix. Windows' `_GRT` (`\_SB.PRTC`) reads 16 bytes at address `0x30200` through the ACPI Bridge Device. Qualcomm's Windows PMIC GLink driver carries that read to the ADSP as owner `0x800e`, opcode `0x101`, payload `{address, length}`. The reply holds the ACPI time buffer (`docs/rtc-2026-12-15.md`). `glymur-bringup/0007` teaches `rtc-qcom-glink` that request: alarms not yet supported. At the owner's request ("drop all safety nets") Linux may also set this clock (`allow-set-time`), in local time as Windows keeps it; the installer runs `timedatectl set-local-rtc 1`. A udev rule and a oneshot service set the system clock from it at boot; Windows keeps the clock in local time, so the runbook sets `timedatectl set-local-rtc 1`.

Also in `-28`:
- **Base:** qcom-next's snapshot `0abb9e44ed4a` (`qcom-next-7.4-rc5-20261215`). All 54 patches carry over; two are reworked (the Mahua Iris node, the UCSI alt-mode fix).
- **Build fixes:** three small patches fix build errors in the snapshot's ICE and TEE code. ICE and the TEE are built in, as in arm64's defconfig, because the ICE driver and its TEE back-end depend on each other as modules.
- **Daily tree:** drops the GPU cap.
- **Test tree:** retests SCMI without polling, with `scmi-cpufreq` built in.

All four DTBs build and pass the GPIO allow-list; against `-27` they differ only in the GPU table and unused camera pin states. The upstream board DTS dropped the cap too (dtbs_check W=1 clean). Tests: `docs/linux-runbook-28-2026-12-15.md`.

**2026-12-15, night: `-27` booted (test and A/V trees).** Results in `docs/runbook-results-27-2026-12-15.md`. Passes:
- **GPU:** holds 1.7 GHz under load (glmark2 15548; 14338 at the 1.35 GHz cap), with no faults and no corruption, so the cap can go.
- **USB-A:** with HP's PHY values, both applied and read back, 20 of 20 SuperSpeed cycles.
- **Temperature alarm:** the PMH0110 alarm binds with the new ADC driver.
- **Keys:** EC keys and the power key work.
- **Camera shutter:** reported over UVC `privacy` while streaming.

**SCMI without polling fails:** the performance protocol times out on instance 0 and no cpufreq policy exists, so the workaround stays for now. The base protocol on the same instance answered at 1.1 s. The performance query failed at 7.6 s, when the `scmi_perf_domain`/`scmi-cpufreq` modules loaded. Upstream's defconfig builds `scmi-cpufreq` in, which puts that query right after the mailbox probes. `check-scmi-raw.sh` (new) tests this on the next boot without a new kernel. `check-dt-audit.sh`'s USB-C idle step never idled the controllers (dwc3 keeps runtime PM forbidden by default); it now allows it for the step. The runbook gains section D for both, plus a power-key event check.

**2026-12-15, evening: device tree audit.** Every value in the board device tree was checked again against HP's firmware. The live DSDT is byte-identical to the September dump. All pins, interrupts, I2C addresses, HID descriptors, PCIe reset/wake pins, USB controller mapping, panel lanes and thermal trips match HP. Fixed:
- **Rails.** The common Glymur grid would let Linux switch rails off under running devices that HP's tables say need them (the display, NVMe, USB-A). Every rail with more than one HP user now stays on, per the project's rule for shared rails.
- **Touchscreen bus** at HP's 4 mA.
- **Panel compatible**: the ATNA60KJ02 by name; the upstream series gains a one-line binding patch.

Two values had no HP evidence and go to the test tree: the GPU's 1.35 GHz cap (Qualcomm's table allows this speed bin 1.7 GHz) and the SCMI polling workaround (the CPUCP mailbox's `readq()` fix is in `-27`). `-27` rebuilt (sha256 `d8c53c05…`, with `-26`'s follow-ups) and staged on the USB stick: all 86 kit files verified by hash, `grub.cfg` unchanged, FAT clean. The upstream form still passes `dtbs_check`. A new `check-dt-audit.sh` runs the rail, GPU and SCMI checks on the laptop. Also in `-27`, from `-26`'s results: the PMK8850 ADC driver (`CONFIG_QCOM_SPMI_ADC5_GEN3`, for the PMH0110 temperature alarm left deferred) and HP's USB-A PHY values in the test tree, which `-25` dropped by accident. See `docs/dt-audit-2026-12-15.md`; tests: `docs/linux-runbook-27-2026-12-15.md`.

**2026-12-15: upstream check, base moves to 7.4-rc5 for `-27`** (`7.4.0-rc5-glymur-27`, built on the cross-build host). The first check since `-26`. qcom-next's branch is now `65efa5be073d` (`qcom-next-7.4-rc5-20261209`). Five carried patches are in it (two SoundWire and UCSI fixes in 7.4-rc5, the M31 SE0 recovery, and the Mahua Iris binding and driver data as FROMLIST). The other 34 apply, one with a context fix (the Glymur xHCI reset on resume). Ten accepted fixes are added from mainline 7.4-rc7 and linux-next `next-20261214`: GENI I2C, AudioReach, UCSI alt mode, drm/msm, the Glymur CDSP FastRPC context banks, uefisecapp, the battery manager, the Glymur dispcc (so the EFI framebuffer survives the clock driver) and Iris runtime PM. The Mahua Iris node moves to v4 of Qualcomm's series. Upstream on the day: Qualcomm's headset wiring for Glymur and Mahua boards was accepted with a SoundWire multi-master binding that differs from qcom-next's (ours follows qcom-next, so it keeps working on `-27`); a Glymur USB3 PHY tuning patch was posted that bears on the USB-A SuperSpeed drops; and a second Mahua HP laptop, the OmniBook X 16-cp1, has a board device tree under review. Later the same day: ten more accepted linux-next fixes (`backports/0102–0111`: SoundWire, SDCA, APR, GENI serial flow control and `hci_qca` for Bluetooth, SMP2P, AOSS, PDR), and a finding about the regulators. Since `-25`, `mahua.dtsi` includes the common Glymur power grid (`glymur-cob.dtsi`), which puts 20 RPMh rails and the PHY supplies under Linux. 13 match HP's ACPI votes. LDO2_F (NVMe and USB-C PHYs) is 8 mV above HP's, and `-27`'s daily tree sets it to HP's 0.936 V. `-26`'s test and A/V boots of 2026-11-22 ran with these rails (`docs/regulators-cob-2026-12-15.md`). The same grid clears what held the board's upstream series on 2026-11-09: the upstream device tree now passes `dtbs_check` on `next-20261214`. The headset stays on qcom-next's SoundWire stack, which carries jack detection that the accepted form lacks. `-27` rebuilt: package sha256 `af517624…`. See `docs/upstream-check-2026-12-15.md` and `patches/README.md`.

**2026-11-22: `-26` booted (test tree A1 to A7, A/V tree B).** The first Linux 7.4 boot: the panel (the ported eDP fix), input, Wi-Fi, speakers and the GPU work on both trees, and the headset codec binds with 7.4's SDCA driver. Suspend reaches CX, AOSS and DDR sleep for the first time (110 s of a 157 s sleep, on AC), but the 10-minute sleep on battery froze again, as on `-21`. The PMK8850 counter has a fixed offset kept outside the SDAM, so the clock needs the ABD request. No repeater answers on `i2c5`. Iris boots its firmware but H.264 fails; one `--mahua` trial deadlocked the apps SMMU and is removed. The test tree lost HP's USB-A PHY values in `-25` by mistake. `docs/runbook-results-26-2026-11-22.md`.

**2026-11-21: `-23` booted (test tree, runbook A1 to A6 in part).** The boot report's new USB-A section works: HP's two lane-A values were written and read back, and the stick came up at 5000 Mb/s with no link errors. The NVMe link no longer switches rate, and the UEFI test variable is deleted. A full-speed receiver enumerated on USB-C connector 0 at the first attempt, where full speed had always failed with `-71`; it is one sample, and the first test since `-20`'s PHY and repeater changes. Charging is as before. Two test scripts misled. First, the headset test changed nothing: `amixer -c` goes through UCM's control remap, which on this boot adds `Speakers Volume`, shifts every numid by one and loses name lookups; the scripts now use `hw:`. Second, the USB-A stress counted its power cycles as high-speed fallbacks, though a USB 3 device stays on USB 2 after its SuperSpeed link drops until it is reset; every requested SuperSpeed training (10 of 10) succeeded. The stress test now resets after each power cycle and stops the desktop from remounting the stick. Rerun with the fixes, the stick trained SuperSpeed 20 times out of 20 with no real link error (the error count had included the test's own resets), and the headset played its first sound and its microphone recorded on `SWR_MIC0`. Left and right may be swapped (the answers disagree), and jack detection and the button still do not work. The same receiver also enumerated at full speed on connector 1. Results: `docs/runbook-results-23-2026-11-21.md`.

**2026-11-21, evening: kernel `-26`, for the headset and the USB-A repeater** (`7.4.0-rc3-glymur-26`, package sha256 `568bc434…`, built and staged). 7.4's WCD9378 SDCA driver binds only when the codec node says `qcom,sdca-compliant`, so `-25`'s test tree would have lost the headset; `-26` gives the node the 7.4 form. The headset's repeated `-16` turns out to be a read of the microphone selector while the codec sleeps, not the jack itself; detection never reports a plug. `check-headset.sh` now plays the left tone in six streams and compares the SoundWire registers of the streams heard left and right, to place the swap. For USB-A full speed: HP's `I2C6` is mainline `i2c5`, the bus every other Glymur and Mahua board puts its PTN3222 USB repeaters on, and HP's power tables rule out a third SMB2370. The test tree enables `i2c5` for a read-only scan (`check-usb.sh --repeater`). See `docs/headset-2026-11-21.md` and `docs/usb-a-repeater-2026-11-21.md`; tests: `docs/linux-runbook-26-2026-11-21.md`.

**2026-11-21, later: kernel `-25` on Linux 7.4** (`7.4.0-rc3-glymur-25`, package sha256 `c6477f54…`, built and staged). At the owner's request the base moves to qcom-next `c6989d230fe6` (`qcom-next-7.4-rc3-20261120`), Qualcomm's first-party tree on 7.4-rc3. Of the 80 carried patches, 39 are now in the base (our GMEM fix among them) and 39 are rebased. Bjorn Andersson's eDP v8 power-on fix, which the internal display needs at 2.7 Gb/s, is not in 7.4 and is ported onto its reworked eDP PHY code as a Glymur-only path. Qualcomm's 7.4 WCD9378 support dropped the helper our SDCA width fix lived in, so the fix brings it back. One IPQ PHY driver in the base does not compile and is turned off. The daily device tree takes what the test tree proved: the PMK8850 (power key) and the USB-C repeaters' supplies (full-speed USB-C). The USB stick gets an "A/V test device tree" GRUB entry. `-24` is superseded unbooted. Tests: `docs/linux-runbook-25-2026-11-21.md`.

**2026-11-21: kernel `-24`, built and staged** (`7.3.0-glymur-24`, package sha256 `1f4d8ac1…`). `-23`'s first boots gave the first sound from the headset jack and full-speed USB on both USB-C ports, and showed that full speed fails on USB-A, whose eUSB2 repeater is not identified (`docs/runbook-results-23-2026-11-21.md`). `-24` is `-23` plus three things:
- **The clock, by device tree:** a read-only measurement of the PMK8850 RTC's counter and SDAM, to find where the ADSP keeps Windows' time (`docs/rtc-2026-11-21.md`).
- **The EC driver:** it retries the event read and clear, which a review on Omarchy's package found unchecked. One failed transfer could stop all later hotkey events.
- **Video:** Qualcomm's posted Mahua Iris series, in the A/V tree only.

qcom-next moved to 7.4-rc3; the base stays until 7.4 is released, as decided on 2026-11-09. Tests: `docs/linux-runbook-24-2026-11-21.md`.

**2026-11-11, evening: kernel `-23`, for the USB-A SuperSpeed failures.** `7.3.0-glymur-23` (package sha256 `7b951b11…`), built and staged. The boot stick dropped out of SuperSpeed on two of the 13 boots logged since `-14`: on `-14` for 13 minutes before falling back to high speed, and on `-21` for the whole boot. Both times it was from power-on, before any suspend. Every other boot enumerated once and cleanly. HP's ACPI gives this port alone (`\_SB.USB2.PHYC`) two receiver settings for lane A of its USB3 PHY, `0xa0` and `0x90`, where Linux writes Qualcomm's `0xa2` and `0x93`; the USB-C ports have none. `-23` is `-22` plus `glymur-bringup/0006`, which applies such writes from a device-tree property. Only the test tree sets them, so the test and daily entries compare HP's values with Linux's on one kernel. The boot report now records the USB-A link on every boot, and `check-usb.sh --ss-stress` resets and re-trains it on demand. A sweep of all `-20` and `-21` kernel logs found one new item for the suspend work: the Wi-Fi's PCIe link never acknowledges the turn-off request before suspend. It also found the owner's login name and the camera's serial-like manufacturer string in committed captures; both are now scrubbed, and the sanitizer handles them. See `docs/usb-a-superspeed-2026-11-11.md`; tests: `docs/linux-runbook-23-2026-11-11.md`.

**2026-11-11: kernel `-22` built and staged.** `7.3.0-glymur-22` (package sha256 `b0dcc965…`), `-21` plus two Glymur fixes accepted in linux-next: USB2 resume terminations for the eUSB2 PHY (`backports/0087`) and PCIe pipe clocks that keep their memory and peripheral logic on (`backports/0088`, the Glymur part), and without qcom-next's FROMLIST adaptive NVMe link-rate switching, which retrained the SSD's link every few seconds on `-21` and has no suspend hook. `-21`'s results so far: the EC driver v2 corrected and working (Fn lock, the F5-hold timeout with a GNOME OSD through a small shell extension), the SDCA widths fixed (the headset's jack control has its range; the path test is next), four s2idle cycles resumed but the 10-minute battery cycle froze and the SoC still does not reach CX collapse, the RTC service does not support the time request, the UEFI variable survived a reboot (deleting needs the attribute header). Upstream on the day: qcom-next and the laptops trees unchanged, mainline `v7.4-rc2`, linux-next `next-20261110`. Tests: `docs/linux-runbook-22-2026-11-11.md`.

**2026-11-10, evening: kernel `-21` built and staged.** `7.3.0-glymur-21` (package sha256 `d2f8ec9b…`), `-20`'s base and device trees with the fixes from its boots: the corrected EC driver v2, an SDCA fix that gives the WCD9378's statically described controls their widths and types (`upstream/qcom-next/0010`; the headset jack), a revert of Qualcomm's superseded GENI I2C early-resume patch (`backports/0086`; the resume warnings and the EC bus's failed first transfer), and a default-off Iris option that keeps the partial-data buffer to AV1 (`glymur-bringup/0005`). The kit makes suspend s2idle-only and logs the RTC service's replies. First kernel from the 48-core cross-build host (13 minutes). Tests: `docs/linux-runbook-21-2026-11-10.md`.

**2026-11-10: `-20` booted (most of boot A, suspend, boot B, video).** Input, the GPU (glmark2 10881), the hardware RNG and the EC work: F5 cycles the backlight with GNOME's OSD, Left Shift+Fn raises event `0x88`. The CDSP answers FastRPC from Linux (Hexagon v81, HVX, 8 MiB VTCM) once Ubuntu's FastRPC runtime has a machine file; real NPU work still needs a v81 skeleton or Qualcomm's QNN host libraries. The hardware IDs for our stubble pull request are captured. Not working: the PMIC GLink RTC (no reply to `0x68`, so no RTC time or alarm); deep suspend (PSCI system suspend fails with `-95`, and the freeze happened inside a deep attempt), while s2idle cycles resumed; the headset (no jack detection: Qualcomm's DT-side WCD9378 tables leave the control widths at 0); H.264 decode stalls, although the video firmware now boots in every Mahua trial. The EC driver's first v2 had `fn_lock`'s reading inverted, and a write through the action-keys flag left the EC's reply out of step, so the corrected v2 makes it read-only, notifies `kbd_backlight_timeout` on the backlight events (as HP's ACPI reads it) and retries the EC's standby exit on resume. Results: `docs/runbook-results-20-2026-11-10.md`; builds move to a 48-core cross-build host from now on.

**2026-11-09: kernel `-20` built, for a maximal two-boot test.** `7.3.0-glymur-20` (package sha256 `c43e0159…`, rebuilt on 2026-11-10 with the EC series' upstream v2: the read-only `platform::kbd_backlight` LED, an `fn_lock` attribute, HP's modern-standby notices to the EC on suspend and resume, and EC event logging; `docs/ec-review-2026-11-10.md`), same qcom-next base (`17bbb4b37bbc`; qcom-next, linux-next and the laptops tree unchanged, mainline at 7.4-rc2 with nothing new for us). It replaces `-19`, which was never booted. Ten patches are added (`backports/0076–0085`), mostly from Tyler Baker's ASUS Zenbook A16 (Glymur) work and the laptops tree: the Glymur xHCI reset on resume (ported to our dwc3), Wi-Fi and UCSI resume fixes and PCIe GDSC collapse voting for suspend; the M31 eUSB2 PHY's SE0 timeout for the full/low-speed `-71` (#6); Glymur USB 3 PHY settings; the SoundWire page cache for the headset codec. The daily device tree takes over what the test tree proved (the EC event line, the skin-temperature zones, the speakers and microphones, the USB-C repeaters); the test tree keeps the PMK8850, the headset and the repeaters' supplies. A new `-test-av` device tree turns on Iris and DisplayPort (two lanes, as on Qualcomm's Glymur laptops). The kit mounts `efivarfs` read-write (the owner allowed UEFI writes today) and adds `check-suspend.sh`, `check-rtc.sh`, `check-efivars-write.sh` and `check-npu.sh` (HP's CDSP FastRPC shell). Every carried backport that has since been accepted was compared with its upstream commit: all match. Not taken, with reasons: the rest of Qualcomm's Glymur DP PHY v6 (mostly in the base already), the GMU driver v2, the RTC driver v2 (it would write Windows' local-time RTC), the TPM driver (BitLocker). Plan: `docs/kernel-20-plan-2026-11-09.md`; tests: `docs/linux-runbook-20-2026-11-09.md`.

**2026-11-06: kernel `-19` built and staged.** `7.3.0-glymur-19` (package sha256 `67a8bb32…`) on qcom-next `17bbb4b37bbc` (Linux 7.3). Ten carried patches are dropped because the base or 7.4-rc1 has them (two of ours among them, fixed upstream by Qualcomm the same way), 25 accepted fixes are taken from 7.4-rc1 and linux-next, and four Glymur device-tree fixes from the laptops tree. The test device tree adds the headset jack (WCD9378, wired as on Qualcomm's Glymur CRD) and the USB repeaters' 3 V rail (LDO7_B at HP's 3.072 V, for the full/low-speed `-71`, #6). The config adds the RTC through the ADSP's PMIC GLink (read-only), the TRNG and the crypto engine's core driver; qcom-next's crypto algorithm driver does not compile and stays off. A new `-test-iris` DTB and `glymur-bringup/0004` test what Windows does for Mahua's one video core (`docs/video-iris-windows-2026-11-06.md`). Also: sensors closed as absent (#21), the TPM evaluated (`docs/tpm-2026-11-06.md`: the posted Qualcomm driver needs a TrustZone service HP's firmware lacks, and the TPM keeps its state through Windows-side listeners, so Linux sends it nothing), the GMU `sync_state` traced to an upstream series under review (`docs/gmu-sync-state-2026-11-06.md`). Plan: `docs/kernel-19-plan-2026-11-05.md`; tests: `docs/linux-runbook-19-2026-11-05.md`.

**2026-11-05: `-18` booted.** Input works on the new base, and there's no `CMD timeout` at boot. F9 arrives from the EC as `KEY_MICMUTE`, so issue #11's event line works, and the EC interrupt stays quiet. The GPU runs glmark2 at about 10700 with no hang. Audio: the speakers play left and right correctly, and both mute LEDs follow the desktop. There was no DSP stall and no parity error in three boots (about 4 and 24 minutes on 2026-10-24, and at least 12 today) or across three WirePlumber restarts with a tone playing. These runs are short compared with `-17`'s stall at 815 s, so the `0038–0039` bisect is not settled. Charging, USB devices per port and the power button are not tested yet. See `docs/runbook-results-18-2026-11-05.md`.

**2026-10-23, night: kernel `-18` built and staged.** `7.3.0-rc6-glymur-18` (sha256 `61a584de…`) on qcom-next `c7896917e523` (7.3-rc6), which carries Qualcomm's GPR probe-race fix; `backports/0046` restores the GENI I2C clock policy the new base lacks. Iris and the PMIC RTC are off in the test device tree, which removes the WirePlumber stall behind `-17`'s "Dummy Output" and missing microphone; `backports/0038–0039` are out to bisect the DSP stall. Plan and online findings: `docs/kernel-18-plan-2026-10-23.md`; tests: `docs/linux-runbook-18-2026-10-23.md`.

**2026-10-23: first `-17` boot.** UEFI variables read (98, `SmartAmpCalibrationData` among them) but no `RTCInfo`, so still no RTC. At 815 s the audio DSP stopped answering and the GPU locked up within three seconds; the audio session then hung GNOME until it was stopped. The `-16` boot before froze at a blue screen 3.7 s in, with plymouth and an initramfs from a side project; `-17` now gets a matching initramfs, rotated by `install-kernel.sh`. Second boot: the EC interrupt fix works; WirePlumber's v4l2 monitor, blocked by the Iris codec, stalled the audio session (now disabled); the system-wide freezes come from a DSP stall holding the clock prepare lock, which blocks the GPU and the GENI I²C input devices. See `docs/runbook-results-17-2026-10-23.md`.

**2026-10-23, evening: kernel `-17` built and staged.** `7.3.0-rc4-glymur-17` (`glymur-kernel-7.3.0-rc4-glymur-17.tar.gz`, sha256 `2161c744…` after the rebuild below) on qcom-next `1a0586064ee1` with `backports/0027–0043`, `upstream/qcom-next/0005` (EC events from register `0x00`) and `0008`, and `glymur-bringup/0003`; Iris is on again in the test device tree. Rebuilt the same evening with UEFI variables read-only (`upstream/qcom-next/0009`, the EFI pstore backend off) and the PMK8850 RTC reading its offset from UEFI in the test device tree (`docs/uefi-variables-2026-10-23.md`), and plymouth gets HP's firmware logo where the firmware draws it (`docs/boot-logo-2026-10-23.md`). It is on the USB kit with the plain and the speaker filter topologies. Nothing is booted yet; the tests are in `docs/linux-runbook-2026-10-23.md`.

**2026-10-23: tests prepared for `-17`.** Iris: default-off `qcom_iris.diag_*` parameters (`glymur-bringup/0003`) and `check-video.sh --diag` try other pipe counts and cores against the firmware's fuse check, with Iris on again in the test device tree. Audio: `scripts/linux/acdb-extract.py` reads HP's calibration database. HP's deep-buffer EQ is flat, and its low-latency path runs a two-biquad speaker filter (−15 dB below 100 Hz, −9 dB around 500 Hz), now carried in a topology variant (`install-audio.sh --speaker-eq`). That work found an over-read in the kernel's topology configuration parser, fixed in `upstream/qcom-next/0008`. See `docs/audio-speaker-eq-2026-10-23.md`.

**2026-10-23: video and keyboard backlight, read-only analysis.** The Iris firmware's "Monitor" value is a fuse word (`WRAPPER_EFUSE_MONITOR`); on this Mahua die it most likely fuses off one video core or some pipes, and Linux sends Glymur's two cores and four pipes. Windows decodes in hardware with the same firmware. A logged test of the alternatives is proposed for the next test build (`docs/video-iris-fuse-2026-10-23.md`). The keyboard backlight level cannot be set by the OS on Windows either: HP's tables and drivers only set the timeout (`docs/keyboard-backlight-2026-10-23.md`).

**2026-10-23: upstream check.** qcom-next and mainline have not moved. linux-next (`next-20261020`) has accepted six of our backports unchanged, and 14 of its fixes in drivers this laptop uses are taken as `backports/0027–0040`: A8x GPU power votes, a DisplayPort link-training fix, charger-change events and full-battery status from the battery manager, pmic_glink, SCM and AudioReach position fixes. The CLX change for the X2-85 is not taken, because it wedges the GMU on other Glymur laptops, and the Qualcomm TPM driver waits for the owner. No kernel is built yet. See `patches/README.md`.

**2026-10-22: audit of the `-16` work.** The EC driver read events from register `0x05`; HP's `IC10.INTR` reads `0x00`, where a fan notice sat unacknowledged and kept the event line firing. `upstream/qcom-next/0005` is fixed, the Iris one-core patch `0008` is dropped and Iris is off again, the WirePlumber card rule now matches the device name, and the OS-state flag experiment is void (it watched the wrong register; the owner reset the flags through the BIOS). Personal identifiers were rewritten out of the history, and logs are now redacted before they are committed. No kernel is built yet. See `docs/audit-2026-10-22.md`.

**2026-10-21, night: `-16` booted.** EC, thermal zone names, rails, stress and the mute keys and LEDs pass; F9 shows no GNOME icon. Video still fails: the firmware refuses core 0 as well as core 1. Speakers still silent although both amplifiers attach; the tone test ran while they were `UNATTACHED` after a bus resume. The Ubuntu 26.10 upgrade removed `libllvm21` (no GUI) and tripped flash-kernel; both fixed. See `docs/runbook-results-16-2026-10-21.md`.

**2026-10-21, later: kernel `-16` built for the four open problems of `-15`.**
The EC's thermal zones are renamed (`ec-therm1…4-thermal`), the fix of the
EC probe failure. The speaker amplifiers get the supplies every reference
board gives them (L15B 1.8 V, L18B 1.2 V, always on, at HP's voltages);
`-15` left them as dummy regulators, which may be why they drop off the
SoundWire bus after a clash, and `watch-audio.sh` logs the trigger for the
next boot. Iris runs as `qcom,mahua-iris` with one video core
(`upstream/qcom-next/0008`), because the second core's GDSC never came on.
DisplayPort is off again in the test device tree: the failed EDID read and
the display controller's hang trace back to an AUX or alt-mode failure and a
path that commits to a dead link; Qualcomm's newer Glymur DP PHY series is
not taken (it does not merge into our older revisions and the PHY carries
working USB-C). Nothing is booted yet. See
`docs/kernel-16-plan-2026-10-21.md`.

**2026-10-21: runbook on kernel `-15`; the EC never bound.** The test
device tree's thermal zone `ec-thermistor-1-thermal` is over the kernel's
19-character limit, so the EC's hwmon registration, and with it the whole EC
probe, fails with `-22` (no F9, mute LEDs, EC interrupt or skin-temperature
zones). The zones are renamed `ec-therm1…4-thermal`; kernel `-16` will carry
it. Plugging a monitor on 2026-10-20 failed the EDID read, then the display
controller timed out for 12 s and the machine reset. Iris video fails on the
`video_cc_mvs1_gdsc` power domain. Camera RGB and IR frames, the touchscreen
and A2DP work. First SoC power numbers: 8 W idle, 27 W under 12-thread load.
See `docs/runbook-results-2026-10-21.md`.

**2026-10-20: the `-14` crash explained and fixed; names, mute keys and
LEDs; kernel `-15`.** The `-14` crash came about 3 s after the amplifier
unbind, not on rebind: `wsa884x` leaves runtime PM enabled after unbind, and
the pending autosuspend then passes a released (NULL) regmap to
`regcache_cache_only()`. Mainline and linux-next have the same code;
`upstream/qcom-next/0007` fixes it with
`devm_pm_runtime_enable()`. The unbind did confirm the reset
line: both amplifiers left the bus (the `gpio12 : out 0` in the log is the
direction and function, not the level). The built-in audio now carries the
names Windows uses ("Internal Speakers" and "Microphone Array" on
"Qualcomm(R) Aqstic(TM) ACX Static Endpoints Audio Device", via the UCM
profile and a WirePlumber rule). The mute switches drive the F6/F9 LEDs
through ALSA's `snd_ctl_led`, as alsa-ucm-conf does for the ThinkPad T14s,
with the EC LEDs' default triggers set in the EC driver. F9 still sends the
same HID Mute as F6. Its own EC event has never arrived, and HP's ACPI
shows a "who am I"/capabilities handshake Linux never sent; a read-only
test of it, and of the raw keyboard reports, is in
`docs/linux-runbook-2026-10-20.md`. `check-audio.sh` now plays and records through
PipeWire and no longer unbinds the driver. The USB-A episode on the same
boot lasted about 13 minutes from boot; the 141 saved lines are its last
three. qcom-next is unchanged; mainline's one new commit in our drivers
does not apply. Each change was checked for upstream precedent; only the
speaker-LED switch has none. The `-15` test device tree also enables the
Iris video codec, as on the Glymur CRD, with HP's own `qcvss8480.mbn` (the
same 3.6 firmware generation, signed for this laptop), the way upstream
laptops load Windows' video image (`docs/video-iris-2026-10-20.md`), and
DisplayPort over both USB-C ports with the four blocks HP's EliteBook X
G2q and the ThinkPad T14s Gen 7 use (`docs/external-display-2026-10-20.md`), and HP's skin-temperature limits on
the EC thermistors, through the hwmon core's thermal bridge and passive
trips mapped to the CPUs and GPU (`docs/thermal-skin-2026-10-20.md`).
Cluster idle (#14) turned out to be set up on every device-tree boot
already; the boot report now counts it. The next boot's steps are in `docs/linux-runbook-2026-10-20.md`. See
`docs/audio-mute-leds-2026-10-20.md`.

**2026-10-17, later still: it recovered on its own — SuperSpeed gave up,
High-Speed took over.** Follow-up to the entry right below: after ~13
minutes of continuous `usb3-port1: Cannot enable` retries (141
occurrences), the retry loop simply stopped, and the stick enumerated
instead on the same port's separate High-Speed bus (`usb 2-1`, not
`usb 3-1`) and mounted normally — readable, just at 480 Mb/s instead of
5000. No reboot happened; this resolved itself. SuperSpeed itself never
came back this boot (bus 3 stayed a bare root hub). This points at a
transient link-training problem on this one boot rather than a dead
port, a dead stick, or a kernel `-14` regression that blocks USB-A
outright. The unrelated stuck `check-audio.sh` process is still stuck
in `D` state — that part still needs a reboot. See
`docs/usb-a-bringup-2026-09-29.md`.

**2026-10-17, later still: the boot stick's USB-A port never came up all
boot, independent of the audio crash.** Same `-14` test DT boot as below:
the USB-A SuperSpeed port holding the boot stick retried and failed to
enumerate continuously from the very first kernel log lines through the
rest of the session (178+ `Cannot enable. Maybe the USB cable is bad?`,
`device not accepting address, error -71`, `unable to enumerate USB
device`, repeated automatic power cycles, none successful) — `lsusb -t`
showed the SuperSpeed bus with no child device, `lsblk` showed no `sda`
at all. This started well before the `21:15:53` audio Oops, so it isn't
a side effect of that crash; the controller and its PHYs probed
completely normally, so it isn't a probe/binding failure either — this
is a pure hardware-level link-training failure on one physical port, with
the camera on its own separate controller unaffected. The stick was not
unplugged or reseated. Since GRUB reads the kernel from the stick before
Linux's USB driver ever starts, this shouldn't block a reboot, and a
reboot's hardware power-cycle is stronger than the kernel's own failed
retries; worth checking right after the next boot whether it recurs
(kernel `-14` regression) or clears (one-boot glitch). See
`docs/usb-a-bringup-2026-09-29.md`.

**2026-10-17, night: kernel `-14`'s amplifier fix confirmed live, then a
real kernel crash stuck the test.** `check-audio.sh` on the `-14` test
DT: both WSA884x amplifiers show `Attached` on `swr0` only, confirming
the topology/reset-line fix below is correct hardware. `arecord`/`aplay`
then hit `Device or resource busy` — PipeWire/WirePlumber had already
claimed the card through the new UCM profile, a sign that integration is
working, just incompatible with the script's raw-ALSA test method as
written. The unbind/rebind reset check crashed the kernel for real: a
NULL-pointer Oops in `wsa884x_runtime_suspend()`/`regcache_cache_only()`
(`x0` = NULL regmap) from an asynchronous PM-runtime workqueue, right
after unbind — consistent with an unbind-vs-runtime-PM race, not a
fluke. The crashed kworker holds the device's lock forever, so
`check-audio.sh`'s next write (`bind`) is now stuck in `D` state
(unkillable); the system needs a reboot to recover. Separately: USB-A
and the camera are unaffected and working on this same boot; USB-C's own
controllers are bound correctly (the test DT includes the daily tree's
USB support plus the eUSB2 repeaters on top, not less), but neither
`xhci-hcd` instance is registered because nothing is plugged into either
USB-C port right now — not a test-DTB regression, the same "no device,
no xhci instance" behavior as every previous boot's unplugged baseline.
See `docs/audio-headset-path-2026-10-17.md`.

**2026-10-17, evening: audio checked against upstream; kernel `-14`.**
The audio work was rechecked against what Qualcomm and the community
already publish. The HP topology turned out byte-identical to
`linux-msm/audioreach-topology`'s ASUS Zenbook A14 one (same two WSA884x
and two DMICs). The amplifier reset now takes the upstream form: the
Glymur CRD, HP's EliteBook X G2q and the ThinkPad T14s Gen 7 (our exact
layout) all reset through LPASS TLMM GPIO 12, and HP's ACPI pins 204 and
205 are the eGPIOs at 192 + 12 and 192 + 13. So the test device tree
drops the TLMM 204 pin state. The sound card model, and with it the
topology name, follows the upstream `<SoC>-<vendor>-<product>` form
(`MAHUA-HP-OmniBook-5-16-bf1xxx`). The topology installs under
`firmware/updates/` like linux-firmware's board directories. For HP's
tuning, the kernel's static-calibration mechanism, which Qualcomm wrote
for echo cancellation and speaker protection, is the way in.
`upstream/qcom-next/0006` sends that topology data for every module, not
only SMECNS (linux-next still sends it for SMECNS only). HP's ACDB is now
committed from the driver pack, and the per-laptop speaker calibration
(R0 about 7.2 and 7.3 Ω, T0 25 °C) is decoded. qcom-next is unchanged
(`1a0586064ee1`), and mainline has nothing new in our drivers. See
`docs/audio-tuning-2026-10-17.md`.

**2026-10-17, later: direct-to-port retest confirms full/low-speed USB-C
is still broken; the test DT's speakers and microphones tried live.**
Two `check-usb.sh` runs with a mouse receiver plugged straight into each
USB-C port in turn (no hub this time, closing the gap the earlier
hub-based retest left open) both failed identically: `usb 4-1`,
`device descriptor read/64, error -71`, the same signature since `-8`.
No crash either run; the `-12` dwc3 fix still holds. This confirms the
correction below — the bug is not fixed. On the test device tree,
`check-audio.sh` ran for real: the internal microphones recorded a clean
signal on both channels, but both speakers stayed silent — the second
WSA SoundWire bus (`swr3`) never attaches its amplifier (`UNATTACHED`,
vs. `swr0`'s `Attached`), so the stereo playback link fails to prepare
(`ASoC error (-5) at snd_soc_link_prepare()`). Correction: the same log
shows a second amplifier on `swr0` (`sdw:1:0:0217:0204:00:1`, unique ID 1,
attached but without a node), so both amplifiers are on `swr0`, as on the
T14s, and `swr3` is empty; the playback link failed on the absent `swr3`
amplifier. Mic capture is a genuine first working audio path on this
board. See `docs/usb-c-ports-2026-09-29.md` and
`docs/audio-headset-path-2026-10-17.md`.

**2026-10-17, audio: speakers and microphones in test.** HP's driver pack,
registry and ACPI show HP running Qualcomm's Glymur CRD audio
configuration: stereo WSA884x speakers on both WSA SoundWire buses (HP's
ACPI gives the speaker device the `swr0` and `swr3` interrupts and two
GPIOs, 204 and 205) and two DMICs. The headset codec is the WCD9378
(reset GPIO 191), which needs unposted patches and waits. The test device
tree for `-13` and an HP AudioReach topology are staged on the USB
(`install-audio-test.sh`, then `check-audio.sh` on the test device tree).
See `docs/audio-headset-path-2026-10-17.md`.

**2026-10-17, kernel `-13` booted: no regressions; full/low-speed USB-C
still untested.** `check-mesa.sh`, `check-ec.sh` and three `check-usb.sh`
runs (baseline, then a USB 2.0 hub carrying a mass-storage stick and a Dell
wireless receiver, swapped between the two USB-C ports) came back clean,
with no crashes in the boot journal. GPU/Mesa (glmark2 10881) and the EC
(backlight timeout, `kbd_backlight_level`, both mute LEDs) re-confirmed;
the EC hotkey event line is still silent. The receiver enumerated at
12 Mb/s, but as `usb 4-1.2`, behind the high-speed hub: the hub's
transaction translator handled full speed, and the USB-C port itself ran
at high speed, which always worked. Every earlier failure was a device
plugged straight into the port (`usb 3-1`, `4-1`, `5-1`, `error -71`). The
boot also used the daily device tree, which has no eUSB2 repeaters, so
`92757057bb4a` was not in play. A first version of this entry called the
bug fixed; that was wrong. Still to do: a full- or low-speed device
straight into each USB-C port (daily and test device trees), the charger
with `check-battmgr-notify.sh`. With nothing plugged in, the battery reads
82 %, discharging. See `docs/usb-c-ports-2026-09-29.md`.

**2026-10-17, kernel `-13` on a new qcom-next base, staged on the USB;
community pointers checked.** **Test:** `install-from-usb.sh` (kernel
`-13`), boot "Ubuntu on SSD", then `check-mesa.sh`, `check-ec.sh`,
`check-usb.sh` and `check-battmgr-notify.sh` (plug and unplug the charger
while it runs). qcom-next moved to `1a0586064ee1` (7.3-rc4) and now carries
twelve of our backports, including the dwc3-qcom crash fix. Five newer
mainline fixes are added (GPU CX GDSC, UCSI connector mapping, UCSI glink
use-after-free, DP AUX backlight, ADSP stop). Readers of the Reddit post
pointed at the Linux MSM laptops kernel, the LPASS audio series and QSEECOM.
The headset codec turns out to be the WCD9378, which now has a driver. The
laptops kernel was weighed as a new base and rejected in favour of
Qualcomm's first-party qcom-next; four of its fixes are ported after
checking them (battery-manager notifications, two GPI DMA fixes for the
EC's bus, the eDP PHY `CFG_1` value). The new base also enables CoreSight
trace nodes in `glymur.dtsi`; the board device tree turns them off, so the
compiled daily tree enables the same nodes as `-12`. Upstream: the I²C runtime-PM fix is
in mainline (v7.3-rc7), the GMEM fix is in msm-next, and the `lscpu` change
is merged in util-linux. See `docs/community-pointers-2026-10-17.md` and
`patches/README.md`.

**2026-09-30, kernel `-12`, port-swap retest: the crash fix holds, but
full/low-speed USB-C enumeration is still broken.** Two more
`check-usb.sh` runs with the charger and mouse swapped between the two
USB-C ports produced zero crashes across four host-mode role-switches,
confirming the `-12` fix (below) holds under real plug/swap cycling. But
the mouse receiver failed identically every time (`error -71`, `device
descriptor read/64`) on both ports — the same signature as before the
eUSB2 repeater work started. The repeaters still identify correctly, but
that was never proof they fix low-speed signaling, and this confirms
they don't (yet). The crash and the original full/low-speed enumeration
bug are two separate problems: only the crash is fixed. Next step is
checking the repeater's tuning/mode-setting registers against
`phy-qcom-eusb2-repeater.c`, per `docs/usb-c-ports-2026-09-29.md`. See
`docs/usb-dwc3-crash-2026-09-30.md`.

**2026-09-30, kernel `-12`: the dwc3 crash and battery hang both look
fixed.** Same tests re-run after installing a new kernel: zero `Internal
error`/`refcount_t: underflow`/`cannot create duplicate filename`
occurrences anywhere in the boot log, and both `usb_0` and `usb_1`
completed a host-mode role-switch cleanly — the exact transition that
crashed twice before on `-11`. The battery manager reads a real `18`
percent instantly, no timeout, for the first time since it started
hanging this session. GPU/Mesa and the EC both still check out fine.
Root cause and fix aren't independently confirmed from this checkout's
own commits, but the two previously-reliable triggers both completing
cleanly is a strong signal. Worth a few more ordinary-use boots before
calling it closed. See `docs/usb-dwc3-crash-2026-09-30.md`.

**2026-09-30, kernel `-12` staged: the USB-C crash is a known qcom-next bug,
fixed as upstream fixed it.** The crash on `-11` came from qcom-next's
copy of a dwc3-qcom patch that upstream reverted on 2026-09-09 for exactly
this use-after-free on role switch; its duplicate `software_node` warnings
were already in the `-10` logs. `-12` carries the upstream revert and its
acked replacement (`backports/0015–0016`) and nothing else. The `-11` boot
used the daily device tree (the model string has no "(test)"), so the
test items are still untested. **Test:** `install-from-usb.sh` (kernel
`-12`), boot **"Ubuntu on SSD: test device tree"**, then `check-mesa.sh`,
`check-ec.sh`, and `check-usb.sh` after plugging devices and a charger in
and out of both USB-C ports several times. See
`docs/usb-dwc3-crash-2026-09-30.md`.

**2026-09-30, kernel `-11`: the USB-C crash is deterministic — it
reproduced again on a fresh reboot.** After the first crash (below),
rebooting did not help: within ~8 minutes, `check-usb.sh` hit the
identical signature again, this time unambiguous — `refcount_t:
underflow; use-after-free` tearing down a USB-C controller's xhci device,
then the next probe on that corrupted `software_node` dereferences
leftover string data as if it were a pointer, and faults. This is a real,
reproducible kernel bug in `software_node` registration/refcounting for
the dwc3 USB-C controllers on this consolidated test DTB — it will keep
happening on every role-switch cycle until fixed at the kernel level.
Mesa/GPU and the EC both ran clean on the fresh boot beforehand, so
this stays isolated to the USB-C role-switch path. See
`docs/usb-dwc3-crash-2026-09-30.md`.

**2026-09-30, kernel `-11`, first occurrence: a USB-C role-switch hit a CPU
exception, `usb_1` and the battery manager both still broken.** A
wireless mouse receiver enumerated cleanly on `usb_1`, then ~13 s later a
genuine `SP/PC alignment exception` (a jump to a garbage program counter)
hit inside `xhci_plat_probe()` during a dwc3 role-switch for that same
controller. `usb_1` has had no bound `xhci-hcd` since, confirmed across
three `check-usb.sh` runs afterward. A real boot-time bug traces back to
it: `sysfs: cannot create duplicate filename .../software_node` for
*all three* dwc3 controllers (not just the USB-C ones), which also broke
`pmic_glink`'s device-links to the Type-C PHYs — the likely source of the
stale fwnode the crash dereferenced. Within the same ~26 s window UCSI
failed and recovered on its own; the battery manager failed the same way
it has before and has **not** recovered — still hung now, the same false
"0%" as the earlier hang. USB-A and the camera, on separate controllers,
kept working throughout, and GPU/Mesa and the EC (tested minutes earlier)
were unaffected — this is isolated to the USB-C role-switch path, not a
general meltdown. Needs a real kernel fix; a reboot is the only way back
to a fully working system right now. See
`docs/usb-dwc3-crash-2026-09-30.md`.

**2026-09-30, kernel `-11` and Mesa main staged: a daily device tree,
Mahua's own GPU description, a shorter boot menu.**
- **Daily device tree:** everything proven now lives in
  `mahua-hp-omnibook-5-bf1xxx.dts`, booted by "Ubuntu on SSD". What is in
  test (USB-C repeaters, the EC event line) is in `-test.dts`, booted by
  "Ubuntu on SSD: test device tree". The menu drops from ten entries to
  six plus the stock ones (`docs/daily-device-tree-2026-09-30.md`).
- **GPU correction from review:** Qualcomm's Adreno maintainer pointed out
  that Mahua's GPU is not a partial-slice X2-90: Qualcomm describes it as
  its own variant, the X2-85 (3 slices, 15.75 MB of GMEM, its own chip ID).
  Every Mahua board ran it with the X2-90 entry, whose 21 MB of GMEM caused
  the corruption. `-11` carries Qualcomm's posted Mahua GPU series (not yet
  in any tree), and Mesa is built from main, the only Mesa that knows the
  chip (`docs/mahua-gpu-2026-09-30.md`).
- **EC:** HP's ACPI puts a pull-up on the event line that the `-10` DT never
  set, the likely reason no hotkey event arrived; the test DT sets it. The
  backlight level is now readable (`kbd_backlight_level`); only F5 sets it
  (`docs/ec-2026-09-30.md`).
- **Test:** `install-from-usb.sh` (kernel `-11`, Mesa main), boot "Ubuntu on
  SSD: test device tree", then `bash ~/check-mesa.sh` (it also reads the
  chip ID and GMEM size the kernel reports), `sudo bash ~/check-ec.sh`
  (interactive) and `sudo bash ~/check-usb.sh` with a mouse in a USB-C
  port.

**2026-09-30, kernel `-10` booted: backlight timeout and independent mute
LEDs confirmed; the hotkey event line is silent.** Both `-10` corrections
are now proven live, not just argued from ACPI tables: the keyboard
backlight timeout (`30s`/`3min`/`always`) behaves exactly as set, and the
two mute LEDs are genuinely independent — `-9`'s "LED 8 lights both keys"
was residual state left over from a prior Windows session (the EC's LED
state really does persist across reboots and across OSes, confirmed).
New open item: the EC's own hotkey event line (GPIO 66) produced no
events at all in a 30 s capture across F6/F9/F11/F5/Fn — only the generic
keyboard HID path reported anything. The USB-C repeater fix still hasn't
been retested against an actual full/low-speed device (nothing was
plugged into either USB-C port this boot). See `docs/ec-2026-09-30.md`.

**2026-09-30, kernel `-10` staged: EC corrections and hotkeys.** On `-9`
the fan and thermistors worked. The keyboard-backlight command turned out
to be HP's backlight *timeout* (30 s / 3 min / always, as Windows offers),
not the level, which only F5 sets inside the EC; `-10` exposes it as
`kbd_backlight_timeout` and no longer claims a backlight LED. The
"LED 8 lights both keys" reading is unproven: F9's LED was already on
before its own test. `-10` also takes the EC's event line (GPIO 66), so
F9 reports mic mute and F11 its programmable key, as on Windows. The next
boot also installs lscpu from util-linux PR #4657. **Test:**
`install-from-usb.sh`, boot "GPU and USB-A test", `sudo bash
~/check-ec.sh` (interactive), and a mouse in a USB-C port for the
repeater. See `docs/ec-2026-09-30.md`.

**2026-09-30, kernel `-9` booted: EC driver confirmed live, mixed
results.** `hp-omnibook-5-ec` binds cleanly. Fan and thermistor readings
are real and stable (idle fan, 31-36 °C across four sensors). The
keyboard-backlight write doesn't visibly change anything (owner-confirmed
still off after setting all three levels) — likely missing an OS-control
flag the mute-LED path already sends. The mute LEDs are real hardware but
not the assumed 1:1 mapping: `platform::micmute` (LED 9) correctly lights
only F9, but `platform::mute` (LED 8) lights *both* F6 and F9 together.
Also confirmed live this boot: the eUSB2 repeater fix works (`parent PMIC
subtype 0x5f v2.0` on both USB-C ports, no more `error -71`), and the
camera enumerates (`30c9:00d9 HP True Vision FHD Camera`,
`/dev/video0`-`3`). See `docs/ec-2026-09-30.md`.

**2026-09-30, kernel `-8` staged: eUSB2 repeaters for the USB-C ports, the
camera's controller, and the new qcom-next base.**
- **Full/low-speed USB.** Qualcomm's Mahua/Glymur CRD drives each USB-C
  port's eUSB2 PHY through an SMB2370 repeater on SPMI bus 2 (SID 9 →
  `usb_0`, SID 10 → `usb_1`). HP's power votes for those ports include the
  repeaters' two rails (L15B 1.8 V, L7B 3.072 V). Without a repeater node,
  Linux never puts the repeater in host mode. On the ACPI boot, where the
  firmware's setup is untouched, full speed worked (a receiver at 12 Mb/s
  on USB-A).
    - The USB test DT now declares the repeaters.
    - A new driver check (`upstream/qcom-next/0003`) makes each repeater
      verify its PMIC is an SMB2370 before anything writes to it. A wrong
      guess costs that USB-C port's data for the boot, never a write to the
      wrong PMIC.
    - USB-A is unchanged.
- **Camera.** `usb_hs` (the internal camera's controller) is enabled, host
  only.
- **Base.** qcom-next moved to `6b4daa845239` (Nord only); the eDP PHY
  backports were re-ported and Glymur's code is byte-identical.
- **Test:** a mouse in each USB-C port, `check-usb.sh`. See
  `docs/eusb2-repeater-2026-09-30.md`.

**2026-09-30, camera controller identified; audio stopped deliberately at
evidence limits.** The owner asked about the camera (works on ACPI, not
on device-tree boots) and other unsettled bits (keyboard-backlight OS
control, mute LEDs). The camera is a real USB2 peripheral on its own
controller, `usb_hs` (ACPI `QCOM0FEF`), now fully decoded from HP's DSDT
— memory, interrupts, one GPIO, and a PEP rail-vote table matching the
same rails already used successfully today — a good next USB target,
same low risk as the USB-A/USB-C work (worst case: doesn't enumerate).
Not staged yet. See `docs/camera-usb-controller-2026-09-30.md`. Audio's
internal speaker/mic path stopped short of any DT work on purpose: real
but unidentified GPIOs turned up on the audio ACPI devices, and a wrong
guess there risks damaging a speaker or mic, not just failing to work —
a different risk class than GPIO guesses elsewhere in this project. See
`docs/audio-acpi-tree-2026-09-30.md`. Keyboard backlight and the mute
LEDs remain blocked on the same larger, known gap as the fan: the EC
(IC10) has no DT node or driver at all yet — not a quick GPIO fix, a
separate driver-stack undertaking.

**2026-09-30, the battery manager hung mid-session (not a real
battery-empty event).** From 12:21:12, every `qcom-battmgr-*` property
failed with `-110` continuously for 14+ minutes, GNOME showed a false
"0%". ADSP/CDSP stayed running; UCSI (a different client on the same PMIC
GLink transport) kept working the whole time. No PDR/servreg down event
was ever logged for the stuck service — looks like a firmware-side
battery-manager hang, not a Linux bug. Don't trust the percentage if this
recurs; plug in the charger regardless of what's shown. See
`docs/battmgr-hang-2026-09-30.md`.

**2026-09-30, USB full/low-speed devices fail on all three host ports —
an eUSB2 repeater gap, not a bad port.** The owner's mouse was tried on
`usb_0` (hinge), `usb_1` (away from the hinge) and USB-A this boot, and
failed identically on all three — `error -71`, escalating to `WARN:
invalid context state for evaluate context command` — including on USB-A,
which has cleanly enumerated a SuperSpeed stick on every prior boot, and
on `usb_1`, which enumerated that same stick on its SuperSpeed side in
this very boot. High-speed and SuperSpeed work everywhere tried;
full-speed and low-speed fail everywhere tried. This is the predicted,
deliberately-undeclared eUSB2 repeater gap confirmed board-wide: all
three controllers share the same `qcom-m31eusb2-phy` design, and native
eUSB2 without a repeater is typically high-speed-only. Not something a DT
retry fixes without more hardware evidence (a real repeater IC HP's ACPI
doesn't describe). See `docs/usb-c-ports-2026-09-29.md`.

**2026-09-30, GPU bring-up done: confirmed clean on kernel `-7`, the real
desktop.** Booted `7.3.0-rc2-glymur-7`. Zero corruption, and the first
boot in this whole investigation with no `fd_pipe_new2`/`unsupported GPU
id`/software-fallback lines anywhere — `gnome-shell` itself is on the real
Mesa, not just test programs. `glmark2` (GPU default, no overrides) scores
**11570**, a ~400× jump from `-6`'s corrupted default (29): that low score
was the GPU stumbling over out-of-range GMEM accesses every frame, not
just visible noise. No GPU faults or hangs. Root cause, fix, and
confirmation now all line up: the kernel told userspace the wrong GMEM
size for a 3-slice Adreno X2-85; `upstream/qcom-next/0002` corrects it.
Worth upstreaming — qcom-next and mainline msm still have this bug. See
`docs/gpu-corruption-2026-09-30.md`.

**2026-09-30, later still still (kernel `-7` installed):** `install-kernel.sh`
and `install-gpu-firmware.sh` run natively on the SSD install (no WSL/
Windows involved). `/boot/vmlinuz-glymur` and `/boot/glymur-dtb` now point
at `7.3.0-rc2-glymur-7` and its device trees; the previous kernel and DTBs
stay reachable as `.old`. Mesa `26.2.3-2` (already switched on
system-wide) and the cpufreq boot service were already current, so
nothing else needed reinstalling; `charging-watch.sh`, `check-usb.sh` and
`gpu-corruption-test.sh` were refreshed from the USB's newer versions.
**Next: reboot into "device tree (GPU and USB-A test)"** (no GRUB change
needed) and check whether the desktop itself renders clean — the real
test of the GMEM fix, beyond `gpu-corruption-test.sh`'s kmscube-only
confirmation on `-6`.

**2026-09-30, later still (GMEM root cause confirmed exactly as
predicted, without booting `-7` yet):** `gpu-corruption-test.sh`'s second
run, still on kernel `-6`: `sysmem` and `FD_MESA_GMEM=16515072` (the
correct 15.75 MB) or half of that all render clean; the GPU's *default*
path — Mesa trusting the kernel's wrong 21 MB — is the only corrupted
case. Matches the prediction exactly. An over-estimate of GMEM causes the
corruption; an under-estimate is safe. Kernel `-7` itself (which reports
the correct value without any override) is built and staged but not yet
booted on hardware. See `docs/gpu-corruption-2026-09-30.md`.

**2026-09-30, later (kernel `-7`: the GPU corruption's root cause is in
the kernel; log review corrects the USB-C picture):**

- **GPU corruption: root cause found, fix built.** msm tells Mesa the
  X2-85 has 21 MB of GMEM, the size for all four slices, but this part
  runs three. Qualcomm's KGSL reports 21 MB / 4 × 3 = 15.75 MB. Mesa put
  tiles and its caches past the end of real GMEM, so only `sysmem` was
  clean. `-7` adds `upstream/qcom-next/0002`, which reports GMEM for the
  active slices (OpenGL and Vulkan both). `gpu-corruption-test.sh` now
  tests it on either kernel with Mesa's `FD_MESA_GMEM` override. See
  `docs/gpu-corruption-2026-09-30.md`.
- **USB-C, corrected** (`docs/usb-c-ports-2026-09-29.md`):
    - port0 ending as `device` was the charger plugged into it, which is
      correct;
    - the mouse that failed on port0 was low-speed and the hub that worked
      on port1 was high-speed, so a speed problem (eUSB2 repeater) fits as
      well as a port problem. Swap them to tell;
    - every host-to-device role switch logs a kernel WARN (Type-C partner
      links removed out of order);
    - charging through the hub turned the laptop into the USB device and
      the stick disappeared (no data-role swap);
    - SuperSpeed on USB-C is still untested.
- **`charging-watch.sh` fixed:** its trace reader could outlive it and
  trip the hung-task detector.

**2026-09-30 (three results in from kernel `-6`: charging fixed, USB-C data
works on one port, GPU corruption isolated to GMEM tiling):**

- **Charging: fixed.** `charging-watch.sh`, ~5.5 minutes of plug/unplug on
  both ports, logged zero "undefined port" lines (every prior run had one,
  then total silence). Every plug/unplug now tracks correctly in sysfs and
  the firmware's own polled status, battery `Charging`/`Discharging`
  transitions included. See `docs/usb-c-ports-2026-09-29.md`.
- **USB-C data: one port confirmed, one unsettled.** Connector 1 (away
  from the hinge) works as host: `partner=yes`, PD, and a real USB 2.0 hub
  + mass-storage device enumerated and read at 480 Mb/s. Connector 0
  (hinge side) shows a partner but churned through a failed host-mode
  enumeration (`error -71` ×3) before settling as `device` — needs a
  retest with a known-good USB-C drive to isolate. See
  `docs/usb-c-ports-2026-09-29.md`.
- **GPU corruption: isolated to `sysmem` (GMEM tiling).**
  `gpu-corruption-test.sh`'s first run: only the two cases including
  `FD_MESA_DEBUG=sysmem` were clean; linear scanout, `noubwc` and `nolrz`
  alone all stayed corrupted. Points specifically at Mesa's 3-slice
  GMEM/bin-layout tiling, not UBWC compression or LRZ. Workaround:
  `sudo mesa-glymur-run --system off`, or force `FD_MESA_DEBUG=sysmem`.
  Worth reporting upstream. See `docs/gpu-corruption-2026-09-30.md`.

**2026-09-30 (GNOME on the GPU, but corrupted):**

- **What happened.** With `-6` and Mesa `26.2.3-2` system-wide, GNOME
  composites on the Adreno X2-85 (About: "Adreno X2-85"). The screen shows
  noise bands and block-shaped garbage.
- **What isn't the cause.** The kernel's UBWC, GMEM and slice setup match
  Qualcomm's own KGSL driver, and the display was clean with software
  rendering.
- **Suspect.** Mesa's barely tested 3-slice gen8 path.
- **Next.** On a text console (Ctrl+Alt+F3), run `sudo apt install
  kmscube` and then `bash "/media/$USER/UBUNTU 26_0/glymur-tools/kernels/gpu-corruption-test.sh"`.
  It runs a GPU cube with compression, LRZ and GMEM tiling switched off
  one at a time, asks whether each looked clean, and logs the kernel's
  GPU messages.
- **Clean desktop meanwhile.** `sudo mesa-glymur-run --system off`, then
  reboot. See `docs/gpu-corruption-2026-09-30.md`.

**2026-09-30 (kernel `-6`: the charging fix, USB-C ports and system-wide
Mesa, built; waiting for the USB stick to stage):**

- **Kernel `7.3.0-rc2-glymur-6`.** Same qcom-next base (re-fetched: the
  tip is still `e428097a36d`; mainline has nothing newer for these
  drivers). It adds one patch: `pmic_glink_altmode` now acknowledges port
  notifications for ports without a connector node. The missing
  acknowledgement is the likely cause of charging stopping after the
  first unplug (`docs/usb-c-ports-2026-09-29.md`).
- **Device tree ("GPU and USB-A test" entry, shipped in the `-6`
  package).** Both USB-C ports are described from HP's tables: connector
  0 (hinge side) → `usb_0`, connector 1 → `usb_1`, each with its eUSB2
  and QMP PHYs. The firmware's notifications are now carried out and
  acknowledged, and the USB-C ports can carry data.
- **Mesa `26.2.3-2`.** Adds llvmpipe on Ubuntu's LLVM 21.
  `install-from-usb.sh` turns on `mesa-glymur-run --system on`, a
  dynamic-linker switch that should bring gnome-shell onto the GPU.
  `check-mesa.sh` shows which libraries it actually loaded
  (`docs/mesa-x2-85-2026-09-29.md`).
- **Next:**
    1. Once `-6` and Mesa are staged, from "device tree (GPU and USB-A
       test)" (its USB-A port works) run `install-from-usb.sh`.
    2. Reboot into the same entry.
    3. Run `check-mesa.sh`, `check-usb.sh` (with USB-C and USB 2.0
       devices plugged in) and `charging-watch.sh`.

**2026-09-29 (charging lead: unacknowledged port notifications; fix
staged):**

- **Re-timed charging run.** Re-timed with kernel timestamps (the trace
  lines were read late), `charging-watch.sh`'s run shows the 41 W session
  ending at 22:14:55. In the same second the kernel logged
  `pmic_glink_altmode: notification on undefined port 1`. After that, the
  firmware's own connector status never showed a connection again on
  either port.
- **Why.** Our `pmic-glink` node has no connector nodes, and
  `pmic_glink_altmode` only sends the firmware `ALTMODE_PAN_ACK` for
  defined ports. No notification had ever been acknowledged.
- **Staged.** The "device tree (GPU and USB-A test)" DTB on the USB now
  declares two bare `usb-c-connector` nodes (DTB-only, `398b335e…`).
- **Next boot of that entry:** run `sudo bash ~/charging-watch.sh` and
  plug, unplug and replug on both ports. See
  `docs/usb-c-charging-2026-09-29.md`, last section.
- **eDP.** The one blank boot matches a known post-fix eDP link-training
  intermittency (Zenbook A16: `-110` in about 1 of 3 boots). It is
  probably not caused by USB-A (`docs/usb-a-bringup-2026-09-29.md`).

**2026-09-29 (charging: real sessions, unstable negotiation):**
`charging-watch.sh`'s first live run (kernel `-5`): the owner plugged in
about a minute before starting it, and by the time it started a real 41 W
PD session was already up on port1 — proof the port and negotiation can
work for real. After it dropped on its own about a minute later, ~5.5
minutes of plugging/unplugging both ports left sysfs *and* the
firmware's own directly-polled connector status both flat at disconnected
— but two genuine `ucsi_connector_change` hardware interrupts fired
anyway, one per port, each already collapsed back to `connected=0` by the
time it was read. Together with a stray +45.6 W heartbeat read right after
a disconnect, this points at unstable/collapsing negotiation rather than a
missing driver feature. See `docs/usb-c-charging-2026-09-29.md`.

**2026-09-29 (real GPU acceleration confirmed; GNOME's compositor still isn't
using it):** `check-mesa.sh` (Mesa 26.2.3, `/opt/mesa-glymur`) on the GPU
test DT: `mesa-glymur-run eglinfo -B -p gbm`/`-p surfaceless` and
`vulkaninfo` all report the real `Adreno (TM) X2-85` device (not a
fallback), `glmark2` scores 29, and devfreq genuinely ramps to 1.35 GHz
under load — this is real, working hardware rendering and compute, not
just a bound-but-idle GPU. Only GNOME's own compositor (`gnome-shell`)
still shows software rendering: the desktop-wide `environment.d` switch
hasn't taken effect for it across two attempts (once after a disruptive
`systemctl restart user@1000.service`, once after a clean full reboot with
the file genuinely present), even though `gnome-shell` runs as a proper
systemd user unit that should inherit it. Cause not yet found. See
`docs/mesa-x2-85-2026-09-29.md`.

**2026-09-29 (USB-A works; eDP is boot-to-boot flaky on that DT):** the
"device tree (GPU and USB-A test)" entry was booted twice back-to-back,
same DTB and kernel. First boot: everything worked together for the first
time — `usb_2`'s M31 eUSB2 and QMP combo PHYs both bind, and the boot
stick itself enumerates through the internal controller at 5000 Mb/s,
*and* the eDP panel was connected/enabled at 1920x1200 on the same boot.
Second boot, two minutes later: blank screen. Keyboard and the rest of the
system were alive (gdm/gnome-shell started normally, GPU bound) — this was
`msm_dp_ctrl_link_train_1_2` timing out (`ret=-110`) partway through
training, a different failure than the pre-backport `phy poweron failed`
bug, not a hang. Same DTB succeeding once and failing the next boot rules
out a deterministic DT regression; it looks like more of the same
boot-to-boot power/reference-clock marginality already seen in USB-C
charging. Next: reboot "GPU test" (no USB-A) a few times back-to-back to
see if eDP is equally flaky there, to tell a shared-reference-clock
interaction from a general one. See `docs/usb-a-bringup-2026-09-29.md`.

**2026-09-29 (hardware rendering and a USB-A test staged; charging re-read):**

- **Hardware rendering.** "Software Rendering" is a Mesa version gap:
  Ubuntu 26.04's Mesa 26.0.8 has no X2-85 entry, and Mesa **26.2**
  (`0xffff44070031`, both freedreno GL and turnip Vulkan) has one. Mesa
  26.2.3 is built as a normal user, hash-checked against its release notes,
  and staged on the USB. It installs under `/opt/mesa-glymur` beside
  Ubuntu's Mesa: per program with `mesa-glymur-run`, and for the whole
  desktop only after `mesa-glymur-run --desktop on`. See
  `docs/mesa-x2-85-2026-09-29.md`.
- **cpufreq at boot.** A boot service loads `scmi-cpufreq` only on device
  trees that carry the SCMI polling fix.
- **Charging.** The `-4` session's own capture shows the battery
  **charging at 40 W** over PD. Charging on the DT boot is intermittent,
  not absent, and `qcom-battmgr-ac`/`-usb` `ONLINE` do not track the
  charger. `charging-watch.sh` records the firmware's connector status and
  the UCSI tracepoints live. See `docs/usb-c-charging-2026-09-29.md`.

- **USB-A on device-tree boots (staged, untested).** A new entry, "device
  tree (GPU and USB-A test)", is the GPU test DT plus the right-hand USB-A
  port (`usb_2` in host mode and its two PHYs). HP's DSDT and PEP evidence
  map the port onto them. It needs no new kernel. If it works, installs
  from the stick no longer need an ACPI reboot. See
  `docs/usb-a-bringup-2026-09-29.md`.

Next:

1. Boot "device tree (GPU and USB-A test)".
2. If the stick shows up, run
   `sudo bash "/media/$USER/UBUNTU 26_0/glymur-tools/kernels/check-usb.sh"`,
   then `bash ".../install-from-usb.sh"` from the same directory. If it
   doesn't, run the installer from "ACPI, newest glymur kernel" instead.
3. Reboot into the same entry and run `bash ~/check-mesa.sh` on the
   desktop.
4. Run `sudo bash ~/charging-watch.sh`, then plug, unplug and replug,
   typing a note at each step.

**2026-09-29 (GPU and CPU frequency scaling both work, on the GPU test
DT):** booted kernel `7.3.0-rc2-glymur-5`'s "device tree (GPU test)" entry.
The Adreno X2-85 binds, loads GMU firmware (v5.2.38), needs no zap shader
(as on upstream Glymur boards), and `devfreq` actively scales it
310 MHz-1.35 GHz, with the display still live on the same boot. `modprobe
scmi-cpufreq` — which hung the laptop hard in lab run 1 — now falls back to
polling (the upstream SCMI completion-IRQ fix) and gives real frequency
policies up to 4.03 GHz. GL/Vulkan still show "Software Rendering": the
installed Mesa (`26.0.8`) has no hardware-table entry for this chip ID yet
— a userspace/Mesa version gap, not a kernel or DT problem. See
`docs/gpu-bringup-run1-2026-09-29.md`. Neither GPU nor cpufreq is carried
by the full/minimal DTs yet.

USB-C charging: five unplug/replug attempts on `-5` showed nothing in
sysfs or the kernel log, although the owner saw the charging LED light
once. The later entry above re-reads this with the `-4` capture.

**2026-09-29 (the eDP panel works):** kernel `7.3.0-rc2-glymur-4`
backports Qualcomm's posted v8 eDP PHY programming-sequence fix (Bjorn
Andersson, "phy: qcom: edp: Update v8 programming sequence", June 2026;
`patches/kernel/backports/`, `docs/edp-phy-backport-2026-09-29.md`) and it
works: booted on the **unmodified full DTS**, no `phy poweron failed`
anywhere in the log, link training succeeds on the first attempt at 2
lanes/2.7 Gb/s (the panel's own limit), `eDP-1` shows
`connected`/`enabled` at 1920x1200, and DP-AUX backlight control is live.
This is the first confirmed 2-lane 2.7 Gb/s training report for this
series (the only other public report, an ASUS Zenbook A16, trained at
5.4 Gb/s). Same boot: battery/AC/USB-C power supplies, Bluetooth, Wi-Fi,
and ADSP/CDSP all work; GPU stays safely disabled as designed; there is
still no audio, USB or TPM. See `docs/edp-display-working-2026-09-29.md`
and `docs/edp-phy-backport-2026-09-29.md`. The plain
"device tree (full)" entry (no `drm.debug`) also brings the display up.
USB-C charging does not work yet (cause open,
`docs/usb-c-charging-2026-09-29.md`). Next: audio (SoundWire/LPASS; the
ADSP is already up). Other upstream patches
worth taking next (PUSH_IDLE reset fix, SCMI polling for cpufreq, USB
votes) are in `docs/upstream-patch-survey-2026-09-29.md`.

**2026-09-29 (lane/rate mismatch ruled out; the fault is in the PHY
driver):** the boot-time eDP 2-lane test (below) came back dark. Its
journal shows the panel's own DPCD ceiling is exactly 2 lanes at 2.7 Gb/s —
the same limit the test DTB declares — so msm was never being held back by
the device tree. The failure is `phy phy-faac00.phy.2: phy poweron failed
--> -110`, thrown by the PHY driver itself before link training starts,
identical to the failure the display lab found independently
(`docs/display-lab-run3-2026-09-28.md`) in its own instrumented copy of the
driver. Two different code paths now show the same fault, so it is inside
`phy_qcom_edp_phy_power_on_v8()`/PLL configuration in
`drivers/phy/qualcomm/phy-qcom-edp.c`, not fixable from the DTS. Leading
hypothesis: a 10-register PLL coefficient mismatch between the driver's
hardcoded 2.7 Gb/s table and the firmware's live PLL values. The lab
already has (uncommitted, unbuilt) instrumentation — `lab_fw_pll` — that
substitutes the firmware's PLL values at power-on and four variants (W1-W4)
to test it; that needs a WSL rebuild and a fourth lab run. See
`docs/edp-2lane-test-run1-2026-09-29.md`.

**2026-09-29 (eDP 2-lane test staged):** the lab's display phase hung the
laptop twice, so the firmware's link configuration is now tested at boot
time with the stock drivers. The USB entry "Ubuntu on SSD: eDP test, 2
lanes (device tree)" boots the `-3` kernel with the full DT limited to 2
lanes at up to 2.7 Gb/s, the configuration the firmware runs. msm's retries
never reach it from the full DT's 4 lanes at up to 8.1 Gb/s. It adds DRM
DP debug logging. If the panel lights, the two endpoint properties go into
the full DTS. If it stays dark, wait three minutes before powering off, and
read `journalctl -k -b -1` from the next boot. The GRUB menu was also
cleaned up to 9 entries. See `docs/edp-2lane-test-2026-09-29.md`.

**2026-09-28 (first DT boots):** the minimal DT is the new working
baseline — CPUs, NVMe, native DT input, thermal, cpuidle and Wi-Fi, on the
firmware framebuffer. The full DT reaches userspace cleanly, with HP's
signed ADSP/CDSP firmware attached over the SoCCP, but the eDP panel stays
dark: an eDP link-training failure at the DP PHY (`ret=-11`, "max v_level
reached"), not the GPU-component issue the prior review already guarded
against. The two-rail regulator fix drafted that day is reverted (see
`docs/display-lab-2026-09-28.md`). The first lab run (kit staged from the USB, run on the lab boot) captured
the firmware's link and finished the Bluetooth test, but the laptop hung in
phase 4 when the lab loaded `scmi-cpufreq`, so no display variant ran. The
firmware drives the panel on **2 lanes at 2.7 Gb/s; our DT declares 4 lanes**
(`docs/display-lab-run1-2026-09-28.md`). The fixed kit is at
`~/glymur-lab-kit`. Next: on a display-lab boot, `sudo bash
~/glymur-lab-kit/start-lab.sh` again (phase 5 runs the DPCD dump and ten
variants), and try `data-lanes = <0 1>` in the full DT regardless. A DT boot still has no USB, GPU or audio. Keep booting the minimal DT
otherwise.
See `docs/device-tree-first-boot-2026-09-28.md` and
`docs/device-tree-review-2026-09-28.md`.

**2026-09-27 (first boot):** the qcom-next boot kernel (`7.3.0-rc2-glymur`)
is installed and booted on SSD partition 5, from the USB's GRUB (the SSD's
EFI partition stays untouched). Input, the EC bus/thermal/fan, and CPU idle
carry over from the stock-Ubuntu results, and Wi-Fi now fully associates.
USB-C, the native GPU, Bluetooth, audio, battery/AC/RTC, TPM, and CPU
frequency scaling remain gated behind the device-tree path. Next: fix or
work around the chrony/RTC ACPI-error journal flood, then continue the
device-tree work for the remaining subsystems. See
`docs/qcom-next-first-boot-2026-09-27.md` and
`docs/fan-thermal-windows-2026-09-27.md`.

**2026-09-26 (after reboot):** CPU core idle works with a BIOS-gated DSDT
`_OSC` fix, and the EC bus works over GPI DMA (thermal zones now read).
The remaining power gaps are CPU frequency scaling (no `_CPC`), cluster
idle, battery (PMIC GLink) and the GPU; these point to the device-tree
path. See `docs/cpuidle-and-ec-bus-results-2026-09-26.md`.

**2026-09-26 (live workstation):** the EC bus needs the QUP1 GPI DMA
engine. A derived ACPI GPI driver binds it and its command path works, but
the first live test lost the channels to `async_tx`. Retry after a reboot;
see `docs/ec-gsi-live-test-2026-09-26.md`.

**2026-09-26 (run 2):** the keyboard, touchpad, and touchscreen work under
the stock Ubuntu live kernel with two out-of-tree ACPI modules, and Wi-Fi
scans with HP board data. See `docs/acpi-input-results-run2-2026-09-26.md`.
Remaining gaps:

- the EC bus, which needs GPI DMA;
- battery and AC, and USB-C, via ADSP/PMIC GLink;
- GPU, audio, Bluetooth, suspend.


**2026-09-26:** a staged live-USB test loads two out-of-tree ACPI modules,
for GPIO/PDC interrupts and GENI I²C, into the stock Ubuntu kernel to bring
up the keyboard and touchpad. See `docs/acpi-input-test-2026-09-26.md` and
the audit in `docs/repository-audit-2026-09-26.md`, which supersedes the
clock-hazard reasoning in the next paragraph for qcom-next. Battery, AC, and
USB-C share one missing path: ADSP, then PMIC GLink, then the ABD
GenericSerialBus region.

Previous gate:

The HP UEFI/ACPI path reaches Linux userspace, but Ubuntu registered no I²C adapter. The `i2c_qcom_geni` module loaded without binding any of the five HP `QCOM0F10` controllers; Qualcomm's reviewed `qcom-next` driver also lacks that ACPI ID. Its clock and wrapper assumptions make an ID-only patch unsafe. The HP UCSI ACPI object reported `status=0`, with no USB-C class device. Trace and validate both resource paths before another target boot. Do not flash Qualcomm reference images or load another board's DTB.
