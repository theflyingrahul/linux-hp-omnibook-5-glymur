# HP OmniBook 5 16-bf1xxx device-tree audit, December 28, 2026

This audit covers the tested 16-bf1107nr, board ID `8F47`, with the
X2E-84-100 Mahua SoC. It compares the shipped `7.4.0-glymur-39` daily DTB
and the current daily and fallback sources with the HP 15.06 BIOS capsule,
the laptop's captured ACPI and PEP resources, and Linux and Windows device
enumeration. It follows the [December 15 audit](dt-audit-2026-12-15.md).

A live Windows check confirmed board `8F47` and BIOS F.06. PnP lists
`ACPI\QCOM0FC6` (PML0) and USB `30c9:00d9` (the camera) as started. Both
optional SAR IDs, `QCOM0F9E` and `QCOM0F9F`, were absent from the connected
device list.

## How to read the firmware evidence

The capsule serves several board variants. `uefi_dtbs.elf` has a common
tree at `0xe8`, a Mahua default overlay at `0x69118`, and an X2E-84-100
overlay at `0x52d50`, whose `0x2b5` SoC ID agrees with HP's DSDT. There
are separate type-40 subtype overlays. The Linux log identifies platform
type 40. The full live subtype and the fitted parts still need independent
evidence. XBL, UEFI and ACPI also describe different stages of device setup.
Use an ACPI resource, live enumeration, or physical board evidence before
assigning a firmware candidate to this SKU.

The compiled daily tree has 409 nodes with a `compatible` property, 299
enabled after checking ancestor status, and the fallback has 271 enabled.
The full inventory includes logical buses, CPU topology, endpoints and
Linux-only nodes. A raw `reg`-address join with the firmware gives 22
enabled candidates for manual comparison. The shipped and rebuilt daily
and fallback trees each differ only by removal of `qcom,boost-above-khz`.
The diagnostic I²C6 overlay is built and applied separately. Firmware
hashes and USB driver extraction details are in the
[USB-A investigation](usb-a-receiver-2026-12-28.md#what-the-bios-describes).

## Board paths with matching evidence

| Path | What agrees |
| --- | --- |
| Input and EC | Keyboard `i2c0@0x3a`, touchpad `i2c4@0x15`, touchscreen `i2c8@0x10`, and EC `i2c9@0x76` match HP's 400 kHz resources. IRQ GPIOs 67, 3, 51 and 66 agree in polarity and bias. The lid is GPIO 92, both-edge wake. The PMK8850 power key wakes the tested laptop. [ACPI and pin audit](dt-audit-2026-12-15.md#pins) · [Power-key test](board-v2-results-2026-12-27.md#second-boot-the-rest) |
| USB-C | The two SMB2370 repeaters are on SPMI bus 2, SID 9 and 10, matching the UEFI base and live PMIC subtype. Linux's UCSI data, power and DP routes have been exercised on both connectors. [Port mapping](dt-audit-2026-12-15.md#usb) · [USB-C receiver results](usb-a-receiver-2026-12-28.md#what-was-seen) |
| Display and GPU | HP's PEP describes GPIOs 18 and 70 at 16 mA, active high, and `edp0_hot` on 119. Mahua's eDP PHY votes 0.880 V on LDO2_F_E1 and 1.200 V on LDO4_F_E1, matching Linux. The panel is the Samsung ATNA60KJ02 OLED, trained at two lanes of HBR with AUX brightness. Linux supports the board's four-lane wiring. [Panel evidence](dt-audit-2026-12-15.md#panel) |
| USB camera | HP's `USB4` ACPI resource is the USB2 host at `0x0a200000`. Core/power IRQs map to GIC SPIs 240/246, and wake lines to PDC 57/92. Linux matches the resources and has captured the USB UVC camera. [Camera test](board-v2-results-2026-12-27.md#second-boot-the-rest) |
| Speakers and microphones | Both WSA8845 devices enumerate on `swr0` with shared LPASS GPIO 12 reset and both channels work. The WCD9378 and its GPIO 191 reset match HP's headset resources. [Audio test](board-v2-results-2026-12-27.md#second-boot-the-rest) · [Headset resources](runbook-results-39-2026-12-27.md#the-wake-path-and-the-next-test) |
| PCIe | Wi-Fi uses PCIe4 (`0x01bf0000`) and NVMe uses PCIe5 (`0x01b40000`), matching UEFI routes and live enumeration. HP's PERST#, CLKREQ#, and WAKE# GPIOs match both links. The PCIe4 PHY's 0.912/1.200 V and PCIe5 PHY's 0.936/1.200 V votes agree. The host can offer more lanes or a higher generation than the fitted endpoint negotiates. [PCIe pin evidence](dt-audit-2026-12-15.md#pins) |
| CPU, thermal, DSP | Twelve CPUs and six TSENS windows match Mahua, including all 69 sensor slots. ADSP, CDSP, SOCCP, their firmware DTB reservations, and the `PDP_NS` carveout match the UEFI addresses and sizes. The Linux 86 °C passive CPU trip is a local policy informed by measurements. HP's separate skin-temperature power-limit policy remains open. [CPU results and SCMI work](runbook-results-39-2026-12-27.md#cpu-speed) · [Platform power gaps](not-wired-up-2026-12-25.md#skin-temperature-throttling-is-there-the-power-budget-is-not) |
| PMIC, RTC and pin ownership | The 0.936 V LDO2_F board override and PMK8850 RTC are supported by HP's votes and clock tests. The eight firmware-owned TLMM pins stay reserved, with GPIO 65 reserved as an EC precaution. Linux leaves the firmware-controlled lines it has no consumer for alone. [Rail evidence](regulators-cob-2026-12-15.md) · [RTC results](rtc-2026-12-16.md) · [Reserved pins](reserved-pins-2026-12-27.md) |

## Missing or incomplete descriptions

| Path | Evidence and what remains |
| --- | --- |
| USB-A repeater and I²C6 | `usb_2` has no repeater phandle. BIOS candidates are PTN3222 at `0x4f` and a generic repeater at `0x6f`, both on I²C6 with GPIO 8 reset. HP's SoC overlay corroborates 1.8 V and 3.072 V USB-A HS rail votes. The `-26` probe saw no response at `0x4f`. The `-39` probe with the I²C6 overlay received an ACK at `0x6f`. The part and reset wiring remain open. ACPI also describes the present power-management client `PML0` at `0x08`; its exact part and Linux integration are open. [Firmware evidence and probe](usb-a-receiver-2026-12-28.md#live-probe-result) |
| Headset wake and mic bias | HP's GPIO 193 is a separate both-edge wake resource. Windows explicitly prepares WCD9378 sleep and wake, while Qualcomm's controller wake IRQ test never fired with the current simple clock-stop path. Add a wake description only with matching driver handling and a measured plug/unplug signal. The WCD external bias regulator also needs board evidence. The 1.8 V mic rail in HP's audio votes does not identify that external regulator. [Wake analysis](runbook-results-39-2026-12-27.md#the-wake-path-and-the-next-test) |
| Bluetooth RX wake | HP's `UR15._CRS` has an additional falling-edge wake interrupt on UART RX, GPIO 59. Linux has the main UART IRQ, GPIO 56–59 mux, and GPIO 116 enable. The current GENI driver requests a second wake IRQ as soon as it is supplied, which can steal the RX mux. Pair any DT addition with the UART sleep-pinctrl sequence and validate Bluetooth traffic and suspend. [Qualcomm GENI wake series](https://lore.jethome.com/lkml/20261217-rb2-bt-fix-v3-0-e7cffd2cbdb8%40oss.qualcomm.com/T/) |
| SSD power | XBL enables NVMe slot 6 with PMIC index 1, firmware GPIO 13, active high. It uses the GPIO register block at `0x9540`, consistent with Linux pin 14 if it is the same block. The PMIC index-to-chip mapping and actual supply remain unconfirmed. The current SSD works with firmware power setup and PCIe5 logs dummy supply warnings. The manually demonstrated PCIe L1.2 latency fix is separate from switching slot power. [SSD results](runbook-results-39-2026-12-27.md#the-ssds-deepest-link-state) |
| Panel and camera power | HP votes LDO8_B at 3.3 V for display. Linux exposes a GPIO-controlled 3.3 V panel regulator without a parent-supply link. The electrical parent has yet to be established. The camera's ACPI/PEP lists GPIOs 9 and 72 and variant rail votes beyond the Linux USB2 PHY supplies. The generic UEFI tree offers I²C camera-repeater entries at `0x4b` and `0x6b`. The fitted webcam already works. A model, wiring match, and a use case are needed before controlling these resources. [Camera and panel pin evidence](dt-audit-2026-12-15.md#pins) |

## Configuration-dependent entries

The shared capsule includes extra PCIe and UFS slots, USB multiport
and retimer entries, MIPI camera configuration, and display alternatives.
HP's ACPI also includes conditional SAR endpoints and an LCD profile.
The tested laptop enumerates one NVMe drive, PCIe Wi-Fi, a USB webcam and
the OLED panel. The USB4-named ACPI node serves the USB2 camera. The
Windows sensor labels correspond to software endpoints on this SKU.
Use live enumeration or board wiring to confirm any additional device
before enabling it in the daily DT.
[Windows device inventory](windows-linux-device-parity-2026-10-21.md) ·
[Sensor evidence](sensors-2026-12-17.md)
