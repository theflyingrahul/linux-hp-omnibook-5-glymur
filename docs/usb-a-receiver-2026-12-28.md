# The receiver in the USB-A port on -39, December 28, 2026

**The LDO7_B test could not be run:** the mouse failed before the rail was switched off, and fails with the normal
device tree too. LDO7_B stays always on; whether the port needs it is still open. Logs:
`captures/2026-12-27-k39/usb-a-*.txt`. Test: `docs/linux-runbook-usb-a-rail-2026-12-27.md`.

## What was seen

A Dell receiver (full speed), plugged in directly, both USB-C ports otherwise empty:

| Boot | Port | Result |
| --- | --- | --- |
| `-39`, test tree (LDO7_B not always on) | USB-A | found, then `-71`; mouse sends nothing. `FAIL` in step 1, rail with 2 users |
| `-39`, normal tree (always on) | USB-A | the same, on each plug (`-71`, `-75`, `-32`) |
| `-39`, normal tree, same boot | first and second USB-C | found at the first try, no error |
| `-39`, then again | USB-A | `-71` |

**On earlier kernels it was never shown to be reliable:** `-23` ran for about a minute and then kept resetting;
linux-next failed, though its tree keeps LDO7_B on. `-38` worked, but that was **one plug of 5 s**: "all three times" in
`docs/runbook-results-38-2026-12-27.md` was one plug in each of the three ports.

## Why

**The USB-A port's eUSB2 repeater is not described, in any device tree from `-3` to `-39`** (all those installed were
read). Only the USB-C ports have theirs, and there full speed works. Linux cannot reset or set up a repeater it does
not know, so the port depends on what the firmware left. That is the likely root cause, not proven.

High speed and SuperSpeed are not affected in the same way: the boot stick runs at 5 Gb/s.

Ruled out:

- **LDO7_B:** on for the whole boot in the normal tree.
- **The eight rails that `-39` no longer keeps on:** all are on, the PHY's two included (LDO4_C, LDO4_F_E1).
- **The port's own nodes:** the same in `-38` and `-39`, apart from phandle numbers.
- **The order of plugging:** USB-C first and USB-A last, as on `-38`, changes nothing.

Earlier probes found no SMB2370 at SPMI SID 11 and no response on `i2c5`
at `0x40`–`0x4f`. [SPMI and I²C investigation](usb-a-repeater-2026-11-21.md) ·
[Kernel `-26` results](runbook-results-26-2026-11-22.md#a5-usb)

## What the BIOS describes

HP's 15.06 capsule from the Windows driver store contains `uefi_dtbs.elf`, an
XZ-compressed file in the capsule's FAT image. Its base device tree at ELF
offset `0xe8` has two repeater entries for `/soc/usb2`, the third controller
(`0x0a000000`, M31 eUSB2 PHY `0x088e0000`). The Mahua overlay at `0x69118`
also uses the `0x088e` PHY address range for `usb2`. The ACPI and Linux
controller mapping is in [the device-tree audit](dt-audit-2026-12-15.md).

| Firmware entry | Model | I²C | Reset |
| --- | --- | --- | --- |
| `usb2/port@0` | NXP PTN3222 | Instance 6, `0x4f` | GPIO 8 |
| `usb2/port@1` | `GENERIC` | Instance 6, `0x6f` | GPIO 8 |

Both entries disable SPMI and retain SID 11 as a disabled option. Instance
6 points to HP's `I2C6` (`QUP0 SE5`, Linux `i2c5` at `0x00b94000`). The
X2E-84-100 overlay at `0x52d50` votes 1.8 V on LDO15_B and 3.072 V on
LDO7_B for USB2 HS, alongside its PHY rails. A type-40 Mahua overlay
(`0x673a8`) changes the port 0 tuning table and keeps its model and address.
The laptop's ACPI-boot log has a one-port USB2 root hub on this controller.
The capsule covers several configurations, so neither firmware entry proves
which repeater is fitted to this laptop. [ACPI-boot USB inventory](usb-input-isolation-test.md)

Ghidra 12.1.4 confirms that the AArch64 `UsbConfigDxe` reads the repeater
configuration per core and port (RVA `0x67e4`). Its initialization and reset
paths use the selected I²C/SPMI settings and configured reset GPIO (RVAs
`0x7f64` and `0x7e50`). The explicit Diodes reset branch applies to core 4.
The USB-A core's `0x6f` entry is still a Diodes PI3EUSB1100/1101-family
candidate because both datasheets list `0xde` as the eight-bit write address
(`0x6f` in Linux's seven-bit notation). The address is insufficient to
distinguish the parts. [PI3EUSB1100 datasheet](https://www.diodes.com/datasheet/download/PI3EUSB1100.pdf) ·
[PI3EUSB1101 datasheet](https://www.diodes.com/datasheet/download/PI3EUSB1101.pdf)

The `-26` probe covered `0x4f` and missed `0x6f`. A device held in reset
can also fail to respond. Confirm the board wiring before using GPIO 8 or
copying the firmware's register writes into Linux.
[PTN3222 reset behavior](https://www.nxp.com/docs/en/data-sheet/PTN3222DUK.pdf#page=5)

Source SHA-256 for `BIOS_eFuse_Payload.cap` is
`3a8d79e3fe9538aac7efd96edc897c11889af674345fb8e1d62e6832d56d5923`.
`UsbConfigDxe` comes from the LZMA region at capsule offset `0x6031fa`,
offset `0x27b2ec` in the decompressed data. Firmware and decompilation stay
in ignored work directories.

### Live probe result

The December 28 probe boot ran `7.4.0-glymur-39` with I²C6 enabled at 100 kHz.
The controller at `0x00b94000` appeared as `i2c-9`, and the direct read probe
reported `RESULT: 0x6f ACK on HP I2C6`. This confirms an I²C device is present
at the address of the BIOS's generic repeater entry. The exact part, reset
wiring, and connection to the USB-A receptacle are still open.

**December 29:** the device tree describes it now, see `docs/usb-a-repeater-test-2026-12-29.md`. The probe entry and its
overlay below are gone.

### Try the probe

Choose **Ubuntu on SSD: -39 USB-A repeater probe** in the stick's GRUB
menu. On that boot, open a terminal in `glymur-tools/follow-up-39/` on the
Ubuntu stick and run `sudo bash test-39-follow-up.sh`. It does a single
read probe at `0x6f` on HP's I²C6 and reports `ACK`, `no ACK`, or an error.
Choose the normal **Ubuntu on SSD** entry for daily use.

### Build the probe device tree

From the repository root, with `BASE_DTB` set to the path of the full `-39`
DTB, build a separate DTB for one test boot. The overlay enables `I2C6` at
100 kHz and adds no I²C clients or reset GPIOs.

```bash
mkdir -p .work/usb-repeater-probe
dtc -@ -I dts -O dtb -o .work/usb-repeater-probe/i2c6.dtbo \
    dts/qcom/mahua-hp-omnibook-5-bf1xxx-usb-repeater-probe.dtso
fdtoverlay -i "$BASE_DTB" -o .work/usb-repeater-probe/usb-repeater-probe.dtb \
    .work/usb-repeater-probe/i2c6.dtbo
```

Select the probe DTB for the test boot while keeping the normal `-39` entry
available. Use the updated `check-usb.sh` to capture the read probe on that
boot. An acknowledgement confirms an I²C target at that address. Identifying
the part and its connection to the receptacle still requires board evidence.

## Next

1. **Was `-38` lucky?** "Previous kernel", the receiver five times into USB-A for 10 s each. If all five
   work, something in `-39` broke it; if not, the port was always unreliable.
2. **Identify the device at `0x6f`.** Use a board marking or schematic to
    distinguish parts that share the address and verify the reset wiring.
3. The LDO7_B test again, once a mouse works there.

Until then: receivers and mice work in the USB-C ports and behind a hub.
