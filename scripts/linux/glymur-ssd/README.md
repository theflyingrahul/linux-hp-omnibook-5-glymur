# SSD install and test scripts

Scripts for the Ubuntu 26.04 root on the internal SSD's Linux partition
(`glymur-root`), booted from the installer USB's GRUB. Most are staged on the
USB under `glymur-tools/kernels/` and run on the laptop.

## Installing

### `install-ssd-root.sh`

Installs Ubuntu 26.04 onto the empty SSD partition, run as root from the RAM
live desktop:

    sudo bash /cdrom/glymur-tools/ssd/install-ssd-root.sh <partition-guid>

Safety:
- It touches only the partition with the given GPT GUID, and only if all of
  these hold:
    - its type is Linux filesystem, it is 150-300 GB and it is on the
      internal NVMe;
    - it is not mounted and has no filesystem (or it is our own
      `glymur-root`, with `--reuse`);
    - the operator types `INSTALL`.
- It never mounts or writes the SSD's EFI partition and never installs a
  boot loader. Until 2026-12-15 it also diverted `grub-install` in the
  target; Ubuntu's grub and shim packages only run `grub-install` when GRUB
  was installed before (`/boot/grub/arm64-efi/core.efi`), so package
  upgrades leave the EFI partition alone without it.
- Windows (BitLocker C:) and Recovery are untouched.

How it builds the target:
- Like Ubuntu's installer (curtin) for the full "Ubuntu Desktop" source, it
  stacks the `minimal`, `minimal.standard` and `minimal.standard.<lang>`
  layers with overlayfs and copies them. Language layers are deltas that
  delete the other languages, and the live layer is excluded.
- Kernel modules are unpacked on the target filesystem, because they don't
  fit the live session's `/run` tmpfs. They go into `usr/lib`, because
  Ubuntu is merged-`/usr`.

Configuration:
- a real machine-id, so the first boot doesn't stop at firstboot prompts;
- the live session's locale, keyboard and time zone;
- NetworkManager for everything;
- a persistent journal;
- `fwupd` unmasked and the boot-loader packages not held (both were
  blocked until 2026-12-15, when the owner allowed them);
- `e2fsck` accepts superblock times "in the future". There is no RTC under
  ACPI (`\_SB.PRTC` reads through PMIC GLink, which isn't up), so the clock
  is wrong until chrony syncs.

It also installs `git` from the kit, and imports the live USB's persistent
home (read-only, `noload`) into `.work/`. Hidden files and directories, which
hold credentials, keys and app settings, are never imported.

### `make-kit.sh`

Assembles what goes onto the USB's FAT partition for the SSD install:

| Path | Contents |
|---|---|
| `glymur-tools/ssd/` | `install-ssd-root.sh`, the kernel tarball, `SHA256SUMS` |
| `glymur-boot/` | `vmlinuz-<krel>` (fallback; GRUB prefers the SSD's copy) |
| `glymur-tools/acpi-override/acpi-override.cpio` | the BIOS-gated `_OSC` fix |
| `glymur-workstation/` | with `REPO_BUNDLE=1`: this checkout as a bundle, and `SHA256SUMS` |
| `grub-entry.cfg` | entries to append to `boot/grub/grub.cfg` |
| `MANIFEST.sha256` | every staged file |

    scripts/linux/glymur-ssd/make-kit.sh <glymur-kernel-*.tar.gz> <partition-guid> [out-dir]

The partition GUID and the output are private; keep them in `.work/`.
Environment variables:
- `DSDT_FIX_DIR` (default `.work/dsdt-osc-fix-F.06`);
- `REPO_BUNDLE` (default `0`; `1` bundles this checkout, `.work` included, for
  the live session and the SSD install);
- `DEBS_DIR` (default `.work/ssd-debs`: `git`, `git-man` and
  `liberror-perl`, fetched with `apt-get download` on an Ubuntu 26.04 arm64
  host).

### `install-from-usb.sh`

One command for any boot that can see the USB stick: an ACPI boot, or
any device-tree boot of kernel `-10` or later, whose USB ports work. Run it as your
normal user; it asks for your password through sudo:

    bash "/media/$USER/UBUNTU 26_0/glymur-tools/kernels/install-from-usb.sh" [--keep-ubuntu-mesa] [kernel release]

It checks every file against `SHA256SUMS`, then installs:
- the kernel package, unless it is already the newest (default: the newest
  staged release);
- the Adreno GPU firmware;
- the newest Mesa build, and switches the system to it (`--keep-ubuntu-mesa`
  skips the switch);
- the scmi-cpufreq boot service;
- Ubuntu's test tools;
- lscpu from util-linux PR #4657 (Oryon-2), into `/usr/local`, when
  `lscpu-oryon2.tar.gz` is staged;
- [adrenotop](https://github.com/theflyingrahul/adrenotop), the GPU monitor,
  into `/usr/local`, when `adrenotop.tar.gz` is staged
  (`scripts/linux/build-adrenotop.sh`);
- the audio topology and UCM profile (`install-audio.sh`), when `audio/` is
  staged;
- HP's video firmware (`qcvss8480.mbn`), when `hp-fw/` is staged;
- from `-20`, `efivarfs` read-write in `/etc/fstab` and HP's CDSP FastRPC
  files; from `-21`, NVMe adaptive link-rate switching off (a udev rule,
  `/etc/udev/rules.d/90-glymur-nvme-speed.rules`: qcom-next's FROMLIST
  feature failed every few seconds here and has no suspend hook), the
  keyboard backlight timeout OSD extension, and s2idle as the only suspend mode
  (`/etc/systemd/sleep.conf.d/glymur-s2idle.conf`, `MemorySleepMode=s2idle`:
  the firmware refuses deep sleep);
- the check scripts, into your home directory.

### `install-kernel.sh`

    sudo bash install-kernel.sh <glymur-kernel-*.tar.gz | build-output-dir>

Installs a kernel from `build-qcom-next-glymur.sh`, as its tarball or its
output directory. `/boot/vmlinuz-glymur` and `/boot/glymur-dtb` point at the
newest kernel and tree ("Ubuntu on SSD" and ACPI), `vmlinuz-glymur.old` and
`glymur-dtb.old` at the last ones that started well ("Ubuntu on SSD:
fallback"), so nothing on the USB or the EFI partition changes. The boot
report tools are refreshed.

    sudo bash install-kernel.sh --tree <dtb>

Installs only a device tree, for the newest kernel, in its own directory.

`glymur-good-boot.sh` decides what a good start is: display, GPU, keyboard,
touchpad, Wi-Fi, audio DSP and battery with at most one missing, and no crash
in the kernel log. The boot report runs it 60 s after each start;
`sudo glymur-good-boot --show` prints the record.

Build with `GLYMUR_SUFFIX=-N` so every build has its own release. Installing
the running release is refused, because it would replace the live kernel's
modules.

    sudo bash install-kernel.sh --next <glymur-kernel-*-next-*.tar.gz>

The linux-next test slot (from 2026-12-17): installs a kernel from
`build-next-glymur.sh` beside the others and points only
`/boot/vmlinuz-next` and `/boot/glymur-dtb-next` at it, booted by "Ubuntu
on SSD: linux-next, upstream device tree (test)". The daily kernel and the
fallback stay. `install-from-usb.sh` installs the kit's newest
`*-next-*` package this way.

### `install-firmware.sh`

    sudo bash install-firmware.sh

Installs HP's firmware from `boards/hp-omnibook-5-16-bf1xxx/firmware`
(checked against its `MANIFEST.tsv`) into `/usr/lib/firmware/updates`, so no
packaged file is replaced:
- **ADSP and CDSP:** `qcom/glymur/hp/omnibook-5-16-bf1xxx/` gets the images,
  dtbs and `.jsn` files, at the `firmware-name` paths in the DTS. The vendor
  directory is lowercase from `-31`'s kit, as in the in-tree HP boards and
  the upstream device tree; `HP` stays as a link for older kernels' device
  trees, and `install-from-usb.sh` moves an existing `HP` directory once.
- **Video (Iris):** `qcvss8480.mbn` into the same directory (from kernel
  `-15`'s test device tree).
- **Bluetooth (QCC2072):** `qca/ornbtfw11.tlv` and `qca/ornnv11.*` are HP's
  "Colorado" `clnbtfw10.tlv`/`clnbtnv10.*` under btqca's "Orion" names.
    - The "10" in HP's names is not the ROM version: the patch header says
      ROM build 0x0101, the ROM 1.1 the controller reports. So btqca asks for
      `ornbtfw11.tlv` and `ornnv11.b<board>`; board 0x17 has its own HP file.
    - These override linux-firmware's generic ROM-1.1 pair with the files
      Windows uses on this laptop. Earlier versions of this script used ROM-10
      names, which btqca never asks for.

### `install-mesa.sh`

    sudo bash install-mesa.sh mesa-glymur-<version>.tar.gz
    mesa-glymur-run eglinfo -B

Installs the Mesa from `build-mesa-glymur.sh` under `/opt/mesa-glymur`, next
to Ubuntu's Mesa, plus `/usr/local/bin/mesa-glymur-run`, which runs one
program with it.

To switch the whole system (login screen, GNOME Shell, Xwayland, every
program), run `sudo mesa-glymur-run --system on`, then reboot.
- It puts `/opt/mesa-glymur` ahead of Ubuntu's Mesa for the dynamic linker
  (`/etc/ld.so.conf.d/00-mesa-glymur.conf`) and adds its Vulkan driver.
- To undo it, log in on a text console (Ctrl+Alt+F3) and run `--system off`.
- `--system status` reports the current state.
- `--desktop on|off` is the older per-user switch (environment.d). It never
  reached GNOME Shell.

### `install-cpufreq-service.sh`, `install-gpu-firmware.sh`

These install the boot service that loads scmi-cpufreq when the device tree
has the SCMI polling fix, and linux-firmware's `gen80100` GPU firmware.

## Checking

All of these write their reports to `/var/log/glymur/` or `~/glymur-logs/`.

### `check-usb.sh`

    sudo bash check-usb.sh [--previous]

The USB report for the device-tree boots. It covers:
- the USB-A port (`usb_2`);
- the USB-C ports: `usb_0` next to the hinge, `usb_1` away from it;
- the camera's controller (`usb_hs`, from `-8`);
- the SPMI PMICs and eUSB2 repeaters (from `-8`);
- full kernel warnings;
- Type-C partners, the topology with each device's controller, and block
  devices.

`--previous` reports on the previous boot's kernel log instead, for when
this boot has no working USB.

Before running it, plug in what you have: a USB stick, hub or phone in each
USB-C port, and a mouse in each port in turn.
- On `-7`, a mouse (low or full speed) failed on all three ports.
- `-8` adds the USB-C repeaters. On USB-A, a mouse is still expected to fail.
- A charger makes its port a sink and USB device, which is correct.

    sudo bash check-usb.sh --ss-stress [cycles]

From `-23`: the USB-A port's SuperSpeed link, which failed on two boots
(`docs/usb-a-superspeed-2026-11-11.md`). It never writes to the stick in
the port. After asking, it unmounts the stick and reads 1 GiB. Then it runs
the cycles (default 20), alternating a USB device reset with a power cycle
of the SuperSpeed port, each followed by a 64 MiB read. After the power
cycle the stick is on the high-speed port, as USB 3 devices do when their
SuperSpeed link drops, so the script resets it there; the stick then tries
SuperSpeed again and the link trains from scratch. Every cycle should end
at SuperSpeed. It counts how often the stick came back at SuperSpeed, at
high speed, or not at all, and the link errors. Automounting is off for
that stick while it runs (a rule in `/run/udev/rules.d/`, removed at the
end). Before 2026-11-21 there was no reset after the power cycle, so every
power cycle ended at high speed by design and half the cycles counted as
high speed. Run it on the test device tree (HP's PHY values) and on
the daily one (Linux's) with the same stick, and compare the two.

### `check-chid.sh`

    sudo bash check-chid.sh

From `-20`, read-only, with no external monitor plugged in: the hardware
IDs (CHIDs) that systemd-stub, Ubuntu's stubble and Omarchy use to pick this
laptop's device tree. It saves `systemd-analyze chid` to
`/var/log/glymur/chid.txt`, the output of stubble's own `hwids.py` (the
format of stubble's `hwids/txt`, with the EDID CHIDs of the panel) to
`stubble-hwids-*.txt`, `fwupdtool hwids` (read-only; the script runs no other fwupd
command) to
`fwupd-hwids-*.txt`, and the SMBIOS strings without serials, the panels
with an EDID and the device tree's compatible to `chid-*.txt`. The kit
carries `hwids.py` as `stubble-hwids.py`, pinned to ubuntu/stubble
`14963a6` (LGPL-2.1); it is not in this repository.

### `test-39.sh`

    sudo bash test-39.sh [--status | --again STEP]

Everything to test on `-39`, resumable: the audio DSP's buffers, CPU speed, heat under full load,
the SSD's deepest link state, the headset, a long sleep with sound on, a sleep with everything
plugged in (`docs/linux-runbook-39-2026-12-27.md`).

### `check-dsp-leak.py`

    sudo python3 check-dsp-leak.py [ROUNDS]

Prepares and closes the microphone and headphone streams without starting them, as PipeWire does,
and sees whether the audio DSP survives. Up to `-38` it does not. Sound programs must be stopped.

### `collect-39.sh`

    sudo bash collect-39.sh [--status | --again STEP | --only STEP]

Everything the fixes for `-39` still need from `-38`, in steps, resumable
(`docs/linux-runbook-39-prep-2026-12-27.md`). It also records the messages to and from the audio
DSP until the next restart, and saves them if the DSP stops answering. On linux-next it asks five
questions about the device tree instead.

### `record-sleeps.py`

    sudo python3 record-sleeps.py

Records each sleep until the lid is open again: length, lowest state, battery, what ended it.
Used by `collect-39.sh`.

### `collect-logs.sh`

    sudo bash collect-logs.sh [RELEASE PATTERN]

Packs the test logs, the DSP dumps and the journals of the last `-38`, `-39` and linux-next boots into one
archive in `glymur-logs/` on the boot stick, or in the home folder. Addresses and
network names are replaced, but the archive is private: do not publish it.

### `test-37.sh`

    sudo bash test-37.sh [--status | --again STEP]

What `-37` changed, one command on every boot. The daily tree has `clock` (fresh
boot only), `touchpad`, `rounds`, `sleep` and `ec`, the test tree `headset` and
`video`, the pin-test tree `pins`; the command ends with what to boot next. Summary:
`/var/log/glymur/test-37-summary.txt`; state: `/var/lib/glymur-test-37`. Steps:
`docs/linux-runbook-37-2026-12-26.md`.

### `test-36.sh`

    sudo bash test-36.sh [--keep-ram | --status | --again STEP]

What `-35` and `-36` changed, one command on every boot. The daily tree has
`panel`, `monitor` and `ramlog`, the test tree `speakers`, `jack`, `suspend` and
`video`, the pin-test tree `pins`; the command ends with what to boot next. Its
`hwkey` step is gone: it hung the laptop. `speakers` plays nothing if the volume cap is missing. Summary:
`/var/log/glymur/test-36-summary.txt`; state: `/var/lib/glymur-test-36`.
Steps: `docs/linux-runbook-36-2026-12-25.md`.

### `test-35.sh`

    sudo bash test-35.sh [--keep-ram | --status | --again STEP]

What kernel `-35` changed, with the same command on every boot of the daily
device tree (`docs/linux-runbook-35-2026-12-25.md`): the panel after three
blanks, the DisplayPort interrupts after a monitor is unplugged, suspend, and
whether the kernel log in RAM outlives a restart or a freeze. Results:
`/var/log/glymur/test-35-summary.txt`; state: `/var/lib/glymur-test-35`.

### `test-34.sh`

    sudo bash test-34.sh [--status | --again STEP]

Everything kernel `-34` needs tested, with the same command on every boot
(`docs/linux-runbook-34-2026-12-24.md`). It runs the steps left for the booted
device tree, judges them itself, records the results in
`/var/log/glymur/test-34-summary.txt` and says what to boot next. State is kept
in `/var/lib/glymur-test-34`. A step that can hang the laptop is marked before
it starts; if the laptop had to be restarted during it, it is recorded as hung
and the kernel log of that boot is saved. Only what changed since the last
tested kernel is in it: a new kernel gets its own list.

### `check-ec.sh`

    sudo bash check-ec.sh [--auto | --keys | --full]

Without an option it asks nothing: it checks the sensors, writes and reads back
the two mute LEDs and the backlight timeout, checks that a wrong timeout is
refused and that the backlight level is read-only, then waits up to 30 s for
one press each of F5, F9 and F11, and prints PASS or FAIL. `--auto` leaves the
keys out, `--keys` does only them.

`--full` is the long report with questions, for a new driver or new EC
firmware, from kernel `-9`; the event line needs
"Ubuntu on SSD: test device tree" (`docs/ec-2026-09-30.md`):
- the EC bus (`i2c9`, `0xa84000`) and the `hp-omnibook-5-ec` driver in the
  kernel log;
- the fan speed and the four EC thermistors, five samples 2 s apart;
- full kernel warnings;
- the keyboard backlight timeout (`kbd_backlight_timeout`, from `-10`):
  it tries `30s` and `always` and asks whether the backlight went off;
- the keyboard backlight level, read-only (`kbd_backlight_level` from
  `-11`; from `-20` the `platform::kbd_backlight` LED, as in the upstream
  v2 driver): it reads it after each of three F5 presses, and on the LED
  also `brightness_hw_changed`, UPower's reading, whether GNOME showed its
  OSD, and that a write is ignored;
- the function-key lock (`fn_lock`, read-only from the corrected v2): F7
  before and after each of two Left Shift+Fn presses, and whether the
  attribute was notified; it never writes the mode;
- the backlight timeout changed from the keyboard: a 3 s hold of F5,
  waiting for a notification on `kbd_backlight_timeout`;
- every EC event the driver logs (`dyndbg`, from `-20`; left on until the
  next boot);
- the F6/F9 mute LEDs (`platform::mute`, `platform::micmute`): it asks
  what Windows last had muted and what is lit, then lights each LED alone;
- the EC event line: its interrupt count and GPIO 66's state;
- a 30 s key capture while you press F6, F9, F11, F5 and Left Shift+Fn, from the
  keyboard, the consumer-control device and the EC hotkeys device;
- the keyboard's HID report descriptor, read-only.

Run `--full` at a terminal on the desktop; it waits for your answers.

If the driver did not bind, it sends HP's read commands by hand with
`i2ctransfer` (from `i2c-tools`), and nothing that changes the EC's
state.

To set the keyboard backlight timeout by hand (`30s`, `3min` or `always`):

    echo always | sudo tee /sys/bus/i2c/devices/9-0076/kbd_backlight_timeout

### `install-audio.sh`, `check-audio.sh`

    sudo bash install-audio.sh [--speaker-eq]
    sudo bash check-audio.sh

The speaker and microphone userspace and test
(`docs/audio-headset-path-2026-10-17.md`). The sound card itself is in the
test device tree, which comes with the kernel package from `-14` on.
With `--speaker-eq` (from `-17`) it installs the topology variant that runs
HP's speaker filter on the DSP (`docs/audio-speaker-eq-2026-10-23.md`)
under the same name; without the option it puts the plain topology back.
`install-audio.sh` takes `audio/` next to it: the AudioReach topology built
from `boards/hp-omnibook-5-16-bf1xxx/audio/` and the ALSA UCM profile from
`boards/hp-omnibook-5-16-bf1xxx/audio/ucm2/`. The kernel asks for
`qcom/glymur/<sound card model>-tplg.bin`; as in linux-firmware, the file
goes into a board directory
(`/usr/lib/firmware/updates/qcom/glymur/hp/omnibook-5-16-bf1xxx/`) with a
link at that name, under `updates/` like the HP firmware, so no package's
file is touched. It removes the `-13` test's topology
(`HP-OmniBook-5-16-bf1xxx-tplg.bin`). The UCM files go to
`/usr/share/alsa/ucm2/` as new files only: it refuses to replace a file the
`alsa-ucm-conf` package owns. Without a UCM profile PipeWire shows "Dummy
Output", because every path of a Qualcomm ASoC card starts switched off in
the mixer; no `alsa-ucm-conf` release has Glymur profiles yet (upstream
`master` has them, Ubuntu 26.04 ships 1.2.15.3). Then boot "Ubuntu on SSD:
test device tree".

`install-audio.sh` also installs the WirePlumber rule from
`boards/hp-omnibook-5-16-bf1xxx/audio/wireplumber/` to
`/etc/wireplumber/wireplumber.conf.d/`, which gives the card and its two
devices the names Windows uses ("Internal Speakers" and "Microphone Array" on
"Qualcomm(R) Aqstic(TM) ACX Static Endpoints Audio Device").

### `check-headset.sh`

    sudo bash check-headset.sh

The headset jack test of `-19`'s test device tree
(`docs/kernel-19-plan-2026-11-05.md`): the WCD9378 on `swr2` with `swr1` as
its data lanes, the reset line (TLMM 191), the modules and kernel log, every
mixer control with its value (the material for the headset UCM, which does
not exist yet) and the jack controls and input devices before and after a
headset is plugged in, read by numid with `GE 35 Detected Mode`. From `-21`
it routes the whole headset path itself, since `-20` and `-21` played nothing
and recorded silence with the RX macro muxes and the TX decimator left at
`ZERO`: the RX macro as alsa-ucm-conf's `rx-macro/HeadphoneEnableSeq.conf`,
`FU 6 Channel Switch` on, the detected jack mode copied into `GE 35 Selected
Mode`, and plays a 1 kHz tone at about -30 dBFS, left then right, with
`aplay` straight to the card while PipeWire is stopped for the test. It then
sets `FU 6 Channel Volume` to a quarter and half of its range with the tone
at each (the codec's two-byte volume writes, `backports/0085`). For the
microphone it routes the TX decimator (`TX DEC0 MUX` SWR_MIC, `TX_AIF1_CAP
Mixer DEC0`) and records 2 s from each of `TX SMIC MUX0`'s twelve SoundWire
inputs while you talk, printing each peak, and offers the loudest back in
the headset: no profile names the WCD9378's input yet. It also asks what was
plugged in, captures the headset buttons from the jack's input device for
15 s, and reads the jack state after unplugging. Every control it changes
is saved first and put back, and PipeWire is restarted, also when the
script stops early. The log goes to
`/var/log/glymur/headset-test-*.txt`. `install-from-usb.sh` copies it to the
home folder with the other checks, and puts the `iris-test/` WirePlumber
file in `~/glymur-iris-test/` without installing it.

`check-audio.sh` lists every SoundWire device that attached (named
link:manufacturer:part:version:unique id, also when no device-tree node
matches), the amplifier reset candidates (LPASS TLMM GPIOs 12 and 13, TLMM
GPIOs 204 and 205; direction and function only), the audio modules and
kernel log, the ALSA card, the UCM profile as `alsaucm` parses it,
PipeWire's view and names (`wpctl status`, `pw-dump`), and the mute
switches, their `ctl-led` binding and the F6/F9 LEDs. Only when asked, it
records 5 s from the microphones and plays a 1 kHz tone at -20 dBFS on the
left, then the right speaker, both through PipeWire as the desktop user
(the card belongs to PipeWire, so raw ALSA access is busy); mutes the
speakers and then the microphones from software, asks which LED is lit and
checks that a recording made while muted is silent (the mute switches are
UCM-created controls, so PipeWire must still mute the samples);
and asks for F6 and F9 presses, recording the mute state, the LEDs and the
EC interrupt count across F9. It no longer unbinds the amplifier driver,
which crashed kernel `-14` (`docs/audio-mute-leds-2026-10-20.md`). The log
goes to `/var/log/glymur/audio-test-*.txt`.

### `watch-audio.sh`

    sudo bash watch-audio.sh [seconds]

Leave it running while using the laptop (default 30 minutes). It logs the
speaker amplifiers' SoundWire status and runtime-PM state, the SoundWire
master's, and the L15B/L18B rails once a second whenever one changes, with a
full dump (reset line, rail use counts, the last kernel messages about
SoundWire, the amplifiers and the APM) at each change, and turns on the
SoundWire and `wsa884x` driver debug messages through dynamic debug. It is
how to find what makes the amplifiers leave the bus
(`docs/audio-speakers-down-2026-10-21.md`). The log goes to
`/var/log/glymur/audio-watch-*.txt`.

### `check-video-formats.py`

    python3 check-video-formats.py [--list] [--prepare] [NAME...]

Decodes every format the Iris video core offers (H.264, HEVC, VP9, AV1; 8-bit
and 10-bit; 720p to 4K) and compares each frame with software, then tries the
encoder. It runs as a normal user and does not change the driver's settings;
without the late core ID the firmware refuses every session. NAME is the start
of a test's name, such as `dec-` or `enc-h264`. It stops at a fault or hang.

### `check-video-options.py`

    sudo python3 check-video-options.py enc-sweep | effects | dec-kinds [NAME...] | compressed

Every encoder control at several values, which of them change the stream, more kinds of
video in the decoder up to 8K, and the compressed frame format. Uses
`check-video-formats.py` beside it and the same two `qcom_iris` options. About a minute
each. Results of `-37`: `docs/video-encoder-more-2026-12-27.md`.

### `check-video.sh`

    sudo bash check-video.sh

The Iris video decoder, from kernel `-15`'s test device tree
(`docs/video-iris-2026-10-20.md`): the firmware file, the kernel log, the
V4L2 devices and their formats, then a 10 s 1080p H.264 clip generated
with `ffmpeg` and decoded in software and with the hardware decoder
(`h264_v4l2m2m`), with the time and CPU each took. It needs `v4l-utils`
and `ffmpeg` (`sudo apt install v4l-utils ffmpeg`). The log goes to
`/var/log/glymur/video-test-*.txt`.

    sudo bash check-video.sh --diag

From kernel `-17`, with the test device tree: the firmware refuses Glymur's
core and pipe settings on this Mahua die (`docs/video-iris-fuse-2026-10-23.md`).
For each trial the script reloads `qcom_iris` with `diag_cores=1` (only
the first video core powered) and a `diag_pipes`/`diag_core_id` setting
(`patches/kernel/glymur-bringup/0003`), decodes a 2 s clip and lists what
the kernel and the firmware logged: the fuse word, the settings sent, and
any refusal. It ends by reloading the module without parameters.

    sudo bash check-video.sh --late-core

Kernel `-34`, test device tree: up to three trials that show the firmware the
other core only while a stream starts (`docs/video-iris-firmware-2026-12-24.md`),
compared frame by frame with the software decode. If one works, also HEVC, VP9
and an encode. It stops when the video core hangs; reboot afterwards.

    sudo bash check-video.sh --core-id N

One decode, then one encode, with another core number, compared frame by frame
with the software decode. For experiments only: no number is known to work
(`docs/video-iris-firmware-2026-12-24.md`), and it can hang the video core.
Test device tree, once per boot; reboot afterwards.

Do not run the next one again: its trials use the core without power, and one
of them locked up the laptop on `-26`.

    sudo bash check-video.sh --mahua

From kernel `-19`, booted with the `-test-iris` device tree (`-test-av`
from `-20`; chosen at the GRUB menu, `docs/linux-runbook-20-2026-11-09.md`
part B): what Windows does
on Mahua (`docs/video-iris-windows-2026-11-06.md`). Every trial loads
`qcom_iris` with `diag_cores=1 diag_core_id=2` and a
`diag_hw_core`/`diag_pwr_ctl`/`diag_pipes` setting
(`patches/kernel/glymur-bringup/0004`): from `-21` first the Windows-like
set with `diag_partial_av1_only=1` (`glymur-bringup/0005`: no partial-data
buffer on H.264, which `-20`'s firmware rejected), then the Windows-like set
as before, without the wrapper power release, without core 1's register
bits, and with 2 pipes. ffmpeg is killed 5 s after its 30 s limit, and if the module can
no longer be unloaded (a stuck decoder) the trials stop. For that boot
`boards/hp-omnibook-5-16-bf1xxx/video/52-no-v4l2-monitor.conf` (staged in
`iris-test/`) keeps WirePlumber off the video nodes.

### `check-display.sh`

    sudo bash check-display.sh

External displays over USB-C, from kernel `-15`'s test device tree
(`docs/external-display-2026-10-20.md`): the DRM connectors and their
modes, each USB-C port's partner and alternate modes (DisplayPort is SVID
`ff01`), the DisplayPort and alt-mode kernel log, and the monitors GNOME
uses. Run it with nothing plugged in, then with a monitor or a USB-C to
DisplayPort/HDMI adapter on one port, then on the other. The log goes to
`/var/log/glymur/display-test-*.txt`.

### `check-battmgr-notify.sh`

    sudo bash check-battmgr-notify.sh [seconds]

From kernel `-13`. While you plug and unplug the charger (60 s by
default), it counts calls to `qcom_battmgr_state_callback`, which
`backports/0023` adds for the Glymur firmware's state notifications
(pmic_glink owner 32782), and to the regular `qcom_battmgr_callback`, with
the function tracer in its own tracing instance. It prints the battmgr AC,
USB and battery state every 10 s. Calls to the state callback on each plug
confirm the patch's premise on this laptop; none means the firmware does
not send them here. The log goes to `/var/log/glymur/battmgr-notify-*.txt`.

### `charging-watch.sh`

    sudo bash charging-watch.sh

Watches USB-C charging live until you type `q`. Type a note and press Enter
whenever something happens ("unplugged", "LED on"); notes are timestamped
into the same log as the machine state. It records:
- every change of the Type-C ports, the UCSI and battmgr power supplies, and
  the battery status (with a heartbeat every 30 s);
- the firmware's own connector status, polled every 2 s through the UCSI
  debugfs command interface (read-only `GET_CONNECTOR_STATUS`), so a missed
  notification can't hide it;
- the UCSI tracepoints and debug messages from `ucsi_glink`, `typec_ucsi`,
  `pmic_glink` and `qcom_battmgr`.

The background readers run as separate process groups, and cleanup (or a
watchdog, if the script dies) kills the whole groups. On 2026-09-30 a `cat
trace_pipe | while read` pair outlived the script and set off hung-task
warnings (`docs/usb-c-charging-2026-09-29.md`).

### `gpu-corruption-test.sh`

    bash gpu-corruption-test.sh

Run it from a text console (Ctrl+Alt+F3), as yourself; it needs `kmscube`.
kmscube renders on the GPU and scans out through KMS, the same path as GNOME
Shell. After each 8-second case, you answer whether the screen was clean.

| Case | Setting | Meaning |
|---|---|---|
| 1 | `FD_MESA_DEBUG=sysmem` | no GMEM (the clean reference) |
| 2 | default | GMEM size from the kernel |
| 3 | `FD_MESA_GMEM` = 15.75 MB | the size for 3 slices |
| 4 | half of that | a safe under-estimate |

On `-6`, only case 2 was corrupted. On `-7`, which has the GMEM fix, all four
are clean (`docs/gpu-corruption-2026-09-30.md`).

### `check-adrenotop.py`

    sudo python3 check-adrenotop.py

Compares adrenotop with the kernel over the same seconds, at rest and with
glmark2 running: load against the sum of all clients' `drm-engine-gpu`, clock
against devfreq, temperature against the hottest `gpuss` zone, power against
the `igpu` energy counter, memory against `drm-resident-memory`. Then its own
CPU use, whether the GPU still goes idle beside it, the keys, a very small
window, and the terminal after `q` and Ctrl+C. It ends only the glmark2 it
started itself. About a minute, no restart, any entry with the GPU on. Results
without host name, user name and command lines: `/var/log/glymur/adrenotop-*/`.

`--video` judges a line only if the programs it is about ran and had the video
unit open before and after it. It starts one that ended again, up to three
times, and then says `SKIP` with its last message.

Power needs root: the kernel keeps `energy_uj` from normal users on purpose, so
without `sudo` adrenotop shows none. The installer does not change that.

`--idle` measures only whether the GPU still goes idle beside it: minimise all
windows and wait two minutes. "Shared with systemd" is what `-36` got wrong: a client
that process 1 or logind only keeps open belongs to the other process that holds it.

`--video` measures only the line for the video unit (Iris): off at rest, who decodes and who
encodes, off again soon after, and that adrenotop neither keeps the unit on nor needs much
CPU while it looks for the programs. About two and a half minutes, needs `ffmpeg` and a
kernel on which hardware video works (`-38` without options).

### `check-power.sh`

    sudo bash check-power.sh [--connected]

Watts from the battery: idle at the darkest screen, with Wi-Fi off, at the brightest screen,
and with all 12 cores busy. With `--connected`, one sleep of 10 minutes, lid open, with everything
plugged in: errors, power, and whether every device is back. The Windows twin is
`scripts/windows/power-profile.ps1` (`docs/power-comparison-2026-12-27.md`).

### `check-idle.sh`

    sudo bash check-idle.sh

Which devices save power while the laptop is awake: the state and speed of both PCIe
links and how often they entered L1 and L1.2, the SSD's own power states, power by
domain, and every device that never slept in 50 s. Reads only. Run it once after a
fresh boot and once after a sleep (`docs/device-power-2026-12-27.md`).

### `check-gpu-test.sh`, `check-mesa.sh`

    sudo bash check-gpu-test.sh [--charging] [--cpufreq]
    bash check-mesa.sh

`check-gpu-test.sh` is the one-boot check of the GPU,
display, CPU frequency scaling and charging. Run `--cpufreq` only with
nothing unsaved: loading scmi-cpufreq without the polling fix hung the laptop
in lab run 1. `check-mesa.sh` checks which Mesa each program and GNOME Shell
use.

### `glymur-boot-report.sh`

Run by `glymur-boot-report.service` 60 s after each boot; it writes
`/var/log/glymur/boot-*.txt`. From `-23` it also reports the USB-A port's
link on every boot: whether the device tree has HP's PHY values, the
kernel's read-back of them, the stick's speed, and a count of link errors.

### `check-hotkeys.sh`

    sudo bash check-hotkeys.sh

From kernel `-16`. Asks for one special key at a time (F1 to F12 on their
own, then each with Fn held, then Fn alone and the Copilot key), ending each step with Enter, and prints
the key codes the kernel saw from the keyboard, the touchpad's consumer
collection, the EC input device and `gpio-keys`. It settles which key sends
what, for the mic-mute work (`docs/runbook-results-16-2026-10-21.md`). The
log goes to `/var/log/glymur/hotkeys-*.txt`.

### `ec-event-capture.sh`

    sudo bash ec-event-capture.sh

Read-only apart from acknowledging events. With the EC driver unbound, it
waits for each falling edge on the EC's event line (GPIO 66), reads
registers `0x00` (the event, as HP's `IC10.INTR` reads it) and `0x05` (what
the driver read up to `-16`), and writes `0` to `0x00` as HP's AML does.
It asks for F9, F11, F6, F5 and Fn one at a time, then rebinds the driver
and restores the LED triggers. It never writes the reference "enable
events" command `0x35`. The log goes to `/var/log/glymur/ec-events-*.txt`.

### `ec-hotkey-flags.sh`

    sudo bash ec-hotkey-flags.sh

**Writes persistent EC state; run only with the owner's go-ahead.** It sets
HP's OS-state flags `0x80` (`APET`, the action-keys mode) and `0x81`
(`SCET`) through mailbox command `0x01`, one trial each, and watches
register `0x00` while F9 and F11 are pressed. The flags cannot be read back
and survive reboots until a BIOS reset. It ends with `0x80` set (clearing it
turns F1–F12 into plain function keys) and `0x81` cleared, and asks the
operator to type a confirmation before writing anything. The log goes to
`/var/log/glymur/ec-flags-*.txt` (`docs/audit-2026-10-22.md`).

### `dump-efivars.sh`

    sudo bash dump-efivars.sh

From kernel `-17`, which lets Linux read the UEFI variables through QSEECOM
(`docs/uefi-variables-2026-10-23.md`). Read-only: it lists every variable
with its size and attributes, copies them into
`/var/log/glymur/efivars-*/efivars.tar.gz` and names the ones that matter
here (`RTCInfo`, `SmartAmpCalibrationData`, `BootOrder`, `SecureBoot`).
The copy holds machine-specific data; keep it in `.work/`, never commit it.
`install-from-usb.sh` mounted `efivarfs` read-only (an `/etc/fstab` line)
from `-17`; from `-20` the line is read-write (the owner allowed writes on
2026-11-09). From the `-28` kit (owner, 2026-12-15) it also turns the EFI
pstore backend on (`/etc/modprobe.d/glymur-efi-pstore.conf`; kernels from
`-29` build it default-on, as upstream and Ubuntu do), removes the
`grub-install` diversion, releases the hold on the grub and shim packages
and unmasks fwupd. It installs no boot loader and flashes nothing.

### `check-efivars-write.sh`

    sudo bash check-efivars-write.sh [--verify | --delete]

From kernel `-20`. Writes one non-volatile variable, `GlymurWriteTest`
under this project's own GUID (32 bytes), reads it back and remembers its
contents in `/var/lib/glymur/`. After a reboot, `--verify` checks that the
variable survived unchanged and deletes it; `--delete` only deletes it.
efivarfs deletes with attributes 0, which Qualcomm's TrustZone variable
service refuses (`rm`: Invalid input, `-21`), so the script then writes only
the variable's 4-byte attribute header, a `SetVariable` with its own
attributes and no data. It writes nothing else; if `efivarfs` is mounted
read-only it remounts it for the test and back.

### `check-rtc.sh`

    sudo bash check-rtc.sh [--set]

From kernel `-29` the RTC is the PMK8850's (`rtc-pm8xxx`, `rtc0`) plus an
offset in Qualcomm's `RTCInfo` UEFI variable, as on HP's EliteBook X G2q
(`docs/rtc-2026-12-16.md`). HP's firmware does not create `RTCInfo`;
`install-from-usb.sh` creates it once with the offset measured on `-26`.
The script lists the RTC devices and their drivers, the boot service
`glymur-rtc-hctosys@rtc0`, the variable's bytes and decoded offset, and
`rtc0` against the system clock. With `--set`, once NTP is synchronised,
it writes the system time to `rtc0` (`hwclock --systohc`, or the
`RTC_SET_TIME` ioctl when `hwclock` is missing, as on Ubuntu 26.04 without
`util-linux-extra`) and shows the variable again. The kernel also writes
`rtc0` every 11 minutes while chrony's `rtcsync` is on. `rtc-pm8xxx`
never writes the PMIC counter here; it moves the offset in `RTCInfo`, at
once for a change of 30 s or more, otherwise at shutdown.

Before `-29` (archived): the script measured the PMK8850 counter and the
SDAM (`-24`, `docs/rtc-2026-11-21.md`) and tested the ADSP's PMIC GLink
RTC service (`-19` to `-28`), which never answered the time request.

### `check-memlat-power.sh`

    sudo bash check-memlat-power.sh [minutes-per-window] [cycles]

From kernel `-31`'s kit. qcom-next's memory-latency devfreq driver reads
back the CPUCP's DDR, LLCC and DDR-QoS votes every 2 ms, about 2,500 SCMI
round trips a second on `apss_cpucp_mbox` (`docs/runbook-results-30-2026-12-17.md`).
On battery with the desktop idle, the script alternates the default
interval and 1000 ms (3 minutes each, 3 cycles by default), and logs each
window's interrupt rate and mean battery power to
`/var/log/glymur/memlat-power-*.txt`. The CPUCP votes either way; only the
read-back slows. It restores the original intervals when it ends.

### `check-speaker-cycle.sh`

    sudo bash check-speaker-cycle.sh [tries]

From kernel `-32`'s kit. Opens the speakers with silence, 20 times by
default, each time after the SoundWire bus has suspended (about 12 s a
try). For each try it logs new bus clashes, parity errors and FIFO or link
errors, and how many amplifiers are still attached, then plays one quiet
tone. For comparing kernels with and without `backports/0115`
(`docs/upstream-check-2026-12-22.md`). Log:
`/var/log/glymur/speaker-cycle-*.txt`.

### `check-npu.sh`

    sudo bash check-npu.sh [dsp-dir]

From kernel `-20`'s kit (issue #20). The kernel side of the NPU is in
every device-tree kernel: the CDSP runs HP's signed firmware and `fastrpc`
binds its compute banks. The script lists the remote processors and
`/dev/fastrpc-*`, installs Qualcomm's FastRPC userspace from the
distribution (`fastrpc-support`, `fastrpc-tests`) if it is missing, and
runs `fastrpc_test` on the CDSP, unsigned and signed, with HP's DSP-side
shell (`fastrpc_shell_3` from HP's Windows NPU driver `qcnspmcdm8480`,
staged in `npu/cdsp/` and installed by `install-from-usb.sh` under
`/usr/share/qcom/glymur/HP/omnibook-5-16-bf1xxx/dsp/cdsp`). Running models
does not need Qualcomm's AI Runtime (QNN): `check-npu-run.sh` below uses
llama.cpp's own DSP module.

### `check-npu-run.sh`

    sudo bash check-npu-run.sh [model.gguf]

From `-34`'s kit, and the last step of `test-34.sh` (issue #20). Real work on
the NPU with llama.cpp's Hexagon backend, which `install-from-usb.sh` unpacks
into `~/glymur-npu` (`npu-llama-<commit>.tar.gz`, built from llama.cpp with
its pinned toolchain image; only the v81 DSP module is kept). One to two
minutes, offline:

1. a session on the CDSP with an unsigned module of our own;
2. `ADD`, 4-bit `MUL_MAT` and `SOFT_MAX` on the NPU, each result compared with
   the CPU's by `test-backend-ops`, up to 15 s each;
3. a language model, on the CPU and then on the NPU: speed, and a short text
   that must name Paris. The kit has Qwen3 0.6B in 4 bits
   (`Qwen3-0.6B-Q4_0.gguf` from `unsloth/Qwen3-0.6B-GGUF`, Apache-2.0), which
   `install-from-usb.sh` puts in `~/glymur-npu`; another GGUF file can be named.

4. `npu-probe` (`scripts/linux/glymur-npu-probe/`), a tiny module of our own,
   after the verdict on the first three and with its own. If llama.cpp fails,
   it tells whether the DSP refuses every unsigned module or only that one.

It fails on a wrong result, when nothing ran, when either DSP stops, or on an
SMMU fault. Programs are ended with `SIGTERM` only. Do not unload `fastrpc`
to recover: others report that it breaks audio until a reboot. Log:
`/var/log/glymur/npu-run-*.txt`.

### `check-devices.sh`

    sudo bash check-devices.sh

Read-only, a few seconds; a step of `test-34.sh`. Lists every device without a
driver, then what the bound ones offer: battery current limiting, power limits,
power supplies, TEE services, watchdog, video, accelerators, and what UPower,
PipeWire, BlueZ and fwupd see. The runtime side of
`docs/hardware-gaps-2026-12-25.md`. Log: `/var/log/glymur/devices-*.txt`.

### `check-cpu-clock.sh`

    sudo bash check-cpu-clock.sh

Asks both CPU clusters for three speeds each and measures the real one with the
cycle counter, as the reported frequency is only the request. 15 s; the governor
is put back. Run it after a fresh boot and after a suspend.

### `check-cpu-boost.sh`

    sudo bash check-cpu-boost.sh

Measures the fast cluster with one to six busy cores, then 45 s of full load and
one more burst. It runs on battery for about 90 s and stops at 100 C. It logs
the active boost setting, when available, and the policy limit without writing
to either.

### `check-power-devices.sh`

    bash check-power-devices.sh [SECONDS]

Battery power by what is plugged in, on battery and without root. Plug devices
in one after another, 30 s apart; it ends with a table by set of devices and
brightness.

### `check-dsp-stall.sh`

    sudo bash check-dsp-stall.sh [ROUNDS] [--silence | --no-audio] [--wifi-off]

Suspends and resumes all drivers without sleeping (`pm_test`), 60 times unless
told otherwise, until the audio DSP stops answering, which can freeze the
laptop. About 5 s a round, and nobody is needed; save everything first. It
notes the open sound streams of each round, and on a stall the kernel log, the
audio services' messages and the blocked tasks. `--silence` plays silence into
each round, so that a stream is open while the drivers suspend; without it none
was seen open in 100 rounds, and the DSP died closing one. `--no-audio` does the same with
the audio services stopped, for comparison. `--wifi-off` closes the Wi-Fi
interface just before each suspend and opens it again after; every run counts
how often the Wi-Fi firmware did not start at first. One line per run goes to
`/var/log/glymur/dsp-stall-summary.txt`.

### `check-suspend.sh`

    sudo bash check-suspend.sh [--drain] [--blockers] [--sync-state] [--deep] [--console] [--keep-ram] [--no-audio]

From `-34` it asks nothing. First five rounds with `pm_test` at `platform`:
every driver's suspend and resume runs, the Wi-Fi firmware's restart included,
and the laptop comes back by itself after 5 s without having slept. Then three
short s2idle sleeps, woken by a key, and one of 2 minutes with the lid closed.
The real-time clock cannot wake this laptop (it refuses alarms).

After each it waits for Wi-Fi (connected, and the router answers) and judges:
the time the drivers took to resume (more than 8 s fails), Wi-Fi, the number of
USB devices, USB errors, a failed Wi-Fi firmware start, and kernel or display
errors. It prints how long the SoC spent in CX collapse, AOSS sleep and DDR low
power (`qcom_stats`, 19.2 MHz ticks) and the wake IRQ; the kernel log and the
device lists go to a second file, `suspend-test-*.txt.log`.

It also measures the time asleep and fails a sleep that ended by itself: under
5 s for the key sleeps, 60 s for the lid, 5 minutes for `--drain`. From `-26` on,
sleeps with the lid open ended after 1 to 2 s on the lid's interrupt. When the
lid line ends a key sleep, the remaining ones run with
`/sys/devices/platform/gpio-keys/power/wakeup` set to `disabled`, and it is
enabled again afterwards.

Suspend stays enabled only when everything passed with `--drain`, and is masked
otherwise. Every
step leaves a synced marker (`check-suspend`) in the persistent journal, so
after a hard reset `journalctl -b -1` shows the last step reached, and a
one-shot unit masks suspend at the next boot.

With `ramoops` (from `-35`) the script also keeps the kernel's consoles on
during the test, so that the log in RAM covers the suspend itself. A round
without sleep bypasses NetworkManager: if the Wi-Fi firmware recovered late, the
script turns Wi-Fi off and on once and says so.

- `--keep-ram`: writes 0 to the EFI variable `MemoryOverwriteRequestControl`,
  so the firmware does not clear the RAM at the next reset. The kernel sets it
  again at every start. Until then, someone who takes the laptop and resets it
  could read what was in the RAM.
- `--drain`: also 10 minutes on battery with the lid closed, for a real drain
  figure. It froze the laptop on `-21`, `-26` and `-31`.
- `--blockers`: lists what can keep the SoC up: crystal and RPMh clock users,
  interconnect votes, regulators, the DSPs and PCIe link power management. It
  reads only the clock framework's counters: `clk_summary` reads every clock's
  hardware and can hang.
- `--sync-state` first writes `state_synced` for every provider still waiting
  for `sync_state` (the clock controllers held by the unbound GPU management
  unit, `docs/gmu-sync-state-2026-11-06.md`), as Tyler Baker did on the ASUS
  Zenbook A16 to reach CX collapse.

### `install-boot-logo.sh`

    sudo bash install-boot-logo.sh [--remove]

Gives plymouth's `bgrt` theme HP's firmware logo, which a device-tree boot
cannot take from the ACPI BGRT (`docs/boot-logo-2026-10-23.md`). It installs
`boot-logo/bgrt-fallback.png` from the USB kit (private: made from HP's
firmware, never committed) as `/usr/share/plymouth/themes/spinner/bgrt-fallback.png`,
diverting a packaged file of that name with `dpkg-divert`. `--remove` puts
the packaged file back. `install-from-usb.sh` runs it when `boot-logo/` is
staged.
