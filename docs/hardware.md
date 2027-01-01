# Hardware

What is in the HP OmniBook 5 16-bf1xxx, as found on a 16-bf1107nr (product `D3ZN3UA`, board `8F47`, BIOS F.06). Where each
value comes from: the [board audit](../notes/docs/device-tree-bios-audit-2026-12-28.md) and the
[pin and rail audit](../notes/docs/dt-audit-2026-12-15.md).

## Parts

| Part | This laptop |
| --- | --- |
| Processor | Snapdragon X2 Elite X2E-84-100, the "Mahua" die: 12 cores in two clusters |
| GPU | Adreno X2-85, chip ID `0x44060030`, 15.75 MB of its own memory |
| Memory | 32 GB LPDDR5X, soldered |
| Panel | Samsung ATNA60KJ02, 16-inch OLED, 1920 × 1200, 60 Hz, touch; eDP, 2 lanes at 2.7 Gb/s |
| SSD | Samsung NVMe, M.2 2280 |
| Wi-Fi, Bluetooth | Qualcomm QCC2072 ("FastConnect C7700"), PCI ID `17cb:1112`, subsystem `103c:8ef3` |
| Speakers | two Qualcomm WSA8845 amplifiers |
| Headset | Qualcomm WCD9378 codec |
| Camera | USB, `30c9:00d9`, colour and infrared |
| Battery | 3 cells, 59 Wh |
| EC | NPCE68Ax, firmware 24.28 |
| Ports | left: two USB-C with charging and DisplayPort. Right: one USB-A |

HP also sells this model with other processors, memory sizes, Wi-Fi cards and panels. Those are untested.

## Names

HP's firmware files and ACPI tables serve two dies, Glymur and Mahua. This laptop has Mahua. Linux describes Mahua in
`mahua.dtsi`, which builds on `glymur.dtsi`, and uses the Glymur drivers for both, so "glymur" appears in most names.

ACPI counts the I2C controllers from 1, Linux from 0.

## Buses

| Device | Linux | Address | Interrupt |
| --- | --- | --- | --- |
| Keyboard, `QTEC0001` | `i2c0` (HP I2C1) | `0x3a` | GPIO 67 |
| Touchpad, `ELAN0189` | `i2c4` (HP I2C5) | `0x15` | GPIO 3 |
| USB-A repeater, Diodes PI3EUSB1100 or 1101 | `i2c5` (HP I2C6) | `0x6f` | reset: GPIO 8 |
| Touchscreen, `ELAN2513` | `i2c8` (HP I2C9) | `0x10` | GPIO 51 |
| EC | `i2c9` (HP IC10) | `0x76` | GPIO 66 |
| Lid | | | GPIO 92 |
| Wi-Fi | `pcie4` | | |
| SSD | `pcie5` | | |
| USB-C, hinge side | `usb_0` | | |
| USB-C, other | `usb_1` | | |
| USB-A | `usb_2` | | |
| Camera | `usb_hs` | | |
| USB-C repeaters, two SMB2370 | SPMI bus 2 | 9 and 10 | |
| Bluetooth | `uart14`, HP `UR15` | | enable: GPIO 116 |
| Speakers | SoundWire `swr0` | | reset: audio pin 12 |
| Headset codec | SoundWire `swr2`, `swr1` | | reset: GPIO 191 |

All I2C buses run at 400 kHz.

## Pins that Linux must not use

| GPIO | Owner |
| --- | --- |
| 4, 5, 10, 11, 44 to 47 | HP's secure firmware, from its own configuration |
| 65 | the EC's reset on other HP laptops; kept away as a precaution |

## SSD partitions

On the tested laptop: 1 the EFI partition, shared with Windows; 3 Windows, encrypted with BitLocker; 4 Recovery; 5 Linux,
labelled `glymur-root`.
