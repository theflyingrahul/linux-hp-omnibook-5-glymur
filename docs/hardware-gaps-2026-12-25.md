# What is not figured out yet, December 25, 2026

A second pass over the whole laptop, after the device table of October 21
(`docs/windows-linux-device-parity-2026-10-21.md`): the kernel side and the
userspace side of every device that is not simply working. Nothing was booted
for it.

## How it was checked

- **Drivers:** every node with a `compatible` in the `-34` daily device tree
  against the module aliases of the `-34` package. 176 enabled nodes have a
  driver. The other 115 have no module alias; read by hand, they are CPUs,
  timers, caches, OPP tables, debug (CoreSight) blocks, and children their
  parent's driver handles. **No enabled device lacks a driver.**
- **Windows:** the ACPI, PCI and USB devices Windows lists today; all report
  no problem.
- **Upstream:** linux-next `next-20261221`, qcom-next `8f886faff6c7`, the
  Linux MSM laptops tree (`bff2ab741014`) and Patchwork, searched by device.

A driver in the package does not prove that the device binds or that anything
uses it. `check-devices.sh`, a step of `test-34.sh`, records that on the next
boot.

## The cause is known or suspected, and `-34` tests it

| Device | What is missing |
| --- | --- |
| Video decoding and encoding (#9) | HP's firmware reads core 0 as fused off (`docs/video-iris-firmware-2026-12-24.md`); a way around it is in `-34` |
| Suspend (#13) | Wi-Fi firmware start on resume (fixes in `-34`), the lid line ending lid-open sleeps, and the freeze in long sleeps on battery |
| TPM (#19) | a driver for HP's message format; the read-only test decides whether one is safe |
| NPU (#20) | below |

## There is a way, and it is not done here

| Device | Kernel | Userspace |
| --- | --- | --- |
| Speakers at full volume (#3) | Srinivas Kandagatla's speaker protection, v6 of 2026-12-16 (25 patches, not merged). It includes the device-tree change for the ThinkPad T14s Gen 7: the same chip, amplifiers and reset pin. Ours lacks the V/I feedback path | a topology with the protection modules and a UCM profile that turns them on. Corrected later the same day: both are published for the T14s, but its excursion limits (0.45 and 0.60 mm) are above HP's 0.38 mm, so HP's records must replace them (`captures/2026-12-25-k34/reports/audio.md`). This laptop's calibration is known |
| Speaker and microphone tuning (#2) | ready (static calibration) | HP's records in a topology of our own |
| Headset jack (#4) | codec and SoundWire multi-master are in linux-next; hardware jack detection is posted (2026-12-05) | linux-msm's topology for the T14s has had headset paths since 2026-11-26 |
| Battery current limiting (#16) | **found in this pass:** the driver (`qcom_bcl_hwmon`, posted, v5) and two sensors are already in `-34`. Nobody has looked at them | nothing reads them |
| Power limits (#16) | `qcom_spel` is loaded; limits were unreadable in October | nothing lowers the limit with the skin temperature, as Windows does (45 W to 20 W) |
| Keyboard backlight level (#12) | the EC acknowledges a write and ignores it; HP's own command is not found | GNOME already follows the level |
| Charger state (#15) | `qcom-battmgr-ac`/`-usb` stay `online=0` while charging. qcom-next carries a multi-port supply patch (2026-12-09), so look there first | UPower follows the kernel |
| Wi-Fi board data (#22) | works with generic data | HP's file is not submitted |

## Nothing usable on Linux

| Device | State |
| --- | --- |
| EVA, the computer-vision block (`QCOM0FD7`) | only its clock controller has a driver. No driver found in any of the trees |
| AV1 encoder | a first driver for Glymur was posted on 2026-12-17 (Dipayaan Roy). HP ships its firmware (`qcav1e8480.mbn`) |
| Pluton and the secure processor (#29) | no driver, no work found. Nothing on a Linux desktop needs them |
| Bluetooth audio offload (`QCOM0FEA`) | no work found; audio goes through the CPU, which works |

USB4 is not on the list: Windows shows no USB4 controller on this laptop.
Upstream is preparing Glymur's clocks for it and keeps the negotiation off for
now. There are no sensors either (#21).

## Works, with an open fault

- USB-A: SuperSpeed was missing on some boots, full-speed devices reset (#6).
- The boot stick dropped off USB after a long sleep on `-33`.
- An external monitor failed to start once after a resume on `-33`.
- CPU frequency scaling needs polling for good: the firmware does not raise
  its doorbell.

## Userspace that a normal installation lacks

- **Mesa:** built here, not from Ubuntu.
- **Audio topology and UCM profile:** from this repository (#5).
- **Firmware:** from HP's driver pack, not from linux-firmware.
- **Cameras in GNOME:** WirePlumber starts before the session may open the
  media devices and misses them until it is restarted. No fix yet.
- **Firmware updates:** `fwupd` is allowed since `-28` and untested.
- **Boot:** needs the USB stick (#27). The board device tree is not upstream
  (#24).

## The NPU

Up to now the processor booted, answered capability queries and said it
accepts unsigned code. No work had run on it, and `status.md` said that models
need Qualcomm's AI Runtime. They do not:

- **llama.cpp's Hexagon backend** builds its own unsigned v81 module and uses
  the mainline `fastrpc` driver with the open FastRPC library. FastRPC 1.0.6,
  installed here, has every function it needs. Others report running it on X2
  Elite laptops under Linux.
- **The device-tree fix it needs is in `-34`.** Three CDSP context banks had
  numbers that do not match their SMMU stream IDs (`59cfafdd4261`). By commit
  title, the bases of `-25` to `-31` lack it, so do not test the NPU there.
- **Limits:** about 3.5 GB per session, so larger models are split over
  several. Buffers beyond the 34-bit window need the extended context bank
  (v2 of 2026-10-07, under review, not in `-34`).
- **QDA**, the DRM driver meant to replace `fastrpc`, is at v4 (2026-11-01) and
  not in linux-next. It offers the same device nodes through a shim.

Built on the cross-build host from llama.cpp `b3c478156` with its pinned
toolchain image; package sha256 `e1e8d9f5…`. In WSL, on ARM without an NPU, the
programs start and the three chosen operations pass on the CPU. The kit
also has a small language model, Qwen3 0.6B in 4 bits (sha256 `33bcc570…`); on
the CPU in WSL it reads 101 and writes about 35 tokens a second and answers
the test question. **Not run on the NPU.** `check-npu-run.sh` is the last step
of `test-34.sh`.

After llama.cpp it runs a tiny module of our own
(`scripts/linux/glymur-npu-probe/`). If llama.cpp fails, that tells whether the
DSP refuses every unsigned module or only that one. The module passes on the
v81 simulator, and HP's shell has every function it needs.

## What to do next, in order

1. Boot `-34` and run `test-34.sh`: it decides video, suspend, the TPM and the
   NPU, and lists what does not bind.
2. Speaker protection: port v6 for the next kernel's test tree, starting with
   the V/I path and the volume cap left on.
3. Charger state and battery current limiting: both may need little, once the
   device list shows what they report.
4. The headset jack, with the T14s topology as the pattern.
