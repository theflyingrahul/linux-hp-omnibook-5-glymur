# The USB-A port's repeater and the one device tree, December 29, 2026

**Not booted yet.** The device tree now describes the USB-A port's eUSB2 repeater, the likely reason why
mice and receivers fail in that port (`docs/usb-a-receiver-2026-12-28.md`). It is also the only tree from
now on.

Runbook: `docs/linux-runbook-2026-12-29.md`.

## Which chip it is

| Evidence | Says |
| --- | --- |
| HP's BIOS, `usb2/port@1` | a repeater at `0x6f` on I2C6, reset on GPIO 8, and a table of eight register values |
| Probe on `-39` | a device answers at `0x6f`; on `-26` none did at `0x4f`, the BIOS's other candidate |
| Datasheet of the Diodes PI3EUSB1100 and 1101 | `0x6f` is one of its four addresses; the reset is active low |
| The same | all six values the BIOS writes to documented registers are valid settings; the other two registers are marked factory use |
| Qualcomm's Glymur CRD in Linux | GPIO 8 is the reset of its repeater too |
| HP's PEP tables and BIOS | 3.072 V (LDO7_B) and 1.8 V (LDO15_B) for this port |

So it is a PI3EUSB1100 or 1101. The test reads its ID registers (`0x14` to `0x16`). The BIOS's entry for the
camera, `0x6b` with GPIO 9, fits the same family; the camera works, so it stays as it is.

[Datasheet](https://www.diodes.com/datasheet/download/PI3EUSB1100.pdf)

## What changed in the tree

- `i2c5` with `redriver@6f`, both supplies and the reset; the USB-A PHY uses it.
- It is bound to the PTN3222's driver, as Linux has none for the Diodes parts. That driver switches the
  supplies and the reset and writes no registers. If the mouse works only after the test writes HP's values, a
  driver has to write them.
- **LDO7_B is no longer always on.** All three repeaters that use it are described now, so
  `docs/linux-runbook-usb-a-rail-2026-12-27.md` is not needed any more.
- `qcom,boost-above-khz` is gone, as decided on December 27.
- Pin check: 31 pins used, 9 reserved. Nothing else differs from `-39`'s tree.

## One tree, and a fallback that is known to start

- `dts/qcom/` holds one tree. The minimal, lab and probe trees are deleted; they are in the history up to `81e4216`.
- 60 s after each start `glymur-good-boot` checks display, GPU, keyboard, touchpad, Wi-Fi, audio DSP, battery
  and the kernel's messages. If at most one is missing and nothing crashed, it records the kernel and tree.
- `install-kernel.sh` makes that record the menu's **fallback** before it installs something new.
  `install-kernel.sh --tree <dtb>` installs only a tree, for the same kernel.
- The menu's "previous kernel" and "minimal device tree" entries became that one entry. "ACPI (no device tree)" stays
  as the last resort. **What is lost:** the firmware-display fallback, if both trees fail.

## The headset's empty recordings: a suspect

The driver always asks the DSP for two channels (`(1 << num_channels) - 1`, and a stream has at least two), but the
mixer profile feeds one, through `DEC0`. The built-in microphones feed two and never failed. That could leave the
DSP's channel counter one step off after each recording, which would fit "every second one is empty". **Not
proven.** The headset test now records eight times with one converter, with both, and with one again, and says
`CAUSE FOUND` only if both converters give eight of eight.

The left and right swap in playback is not explained by this.
