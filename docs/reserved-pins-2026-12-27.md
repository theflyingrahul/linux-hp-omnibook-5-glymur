# Which GPIOs must be reserved, December 27, 2026

**Eight are locked: 4, 5, 10, 11 and 44 to 47.** They come from HP's own firmware, not from other
laptops. A ninth, 65, is reserved as a precaution.
Before, the device trees reserved 15 pins, the union of what other Glymur and Mahua laptops list.

`gpio-reserved-ranges = <4 2>, <10 2>, <44 4>, <65 1>;`

## Where this comes from

HP's BIOS file for this laptop (the F.06 generation) contains TrustZone and its
configuration, unencrypted. Read with Ghidra; the listings stay private.

| Question | Answer in the firmware |
| --- | --- |
| Are pins locked from the start? | No. The static table has one record per pin for 0 to 249, all with the same open permissions |
| Does HP list extra pins to lock (`tlmm_xpu_protection`)? | No, the list is empty |
| Is a pin read to choose the TPM? | No, the type is fixed to the firmware TPM |
| Which serial buses does TrustZone give to others (`qupv3_perms`)? | three, below |

A bus takes its pins with it: lanes 0 and 1 for I2C and I3C, all four for SPI, lanes 2 and 3
for a two-wire UART.

| Bus | Owner | Pins |
| --- | --- | --- |
| `qup0_se1`, I3C | TrustZone | 4, 5 |
| `qup0_se2`, UART | the out-of-band management subsystem | 10, 11 |
| `qup1_se3`, SPI | TrustZone | 44, 45, 46, 47 |

The UART entry exists only for platform type 40, Qualcomm's reference laptop. The device
trees in HP's firmware set that type. Whether the running laptop reports it is not read yet;
if not, reserving 10 and 11 costs nothing.

## The pins that go

| Pins | Reserved by others as | Here |
| --- | --- | --- |
| 6, 7 | the rest of the secure I3C bus | not taken by I3C, open |
| 27, 139 | "TZ trigger", ThinkPad T14s | open, no use found |
| 90, 91 | TPM, Zenbooks | open; no TPM on them here |

**65 stays reserved.** The firmware leaves it open, and whether HP wires it is unknown. But it is
the EC reset on the other HP laptops and on Qualcomm's reference laptop, and the Yoga Slim 7x's
device tree warns that the battery must be unplugged once it is asserted. This laptop has the EC's
event line on 66, next to it, as Qualcomm's board has.

Linux changes no pin that the device tree does not use, so an open pin keeps the state the
firmware gave it.

## The pins in use

Each of the 19 pins of the upstream device tree and the 28 of ours has its own entry in HP's
ACPI tables (`docs/dt-audit-2026-12-15.md`; the headset codec's reset is 191). None is unused.

## State

- `-37`'s pin test read all pins outside the old list of 15 without a fault.
- 6, 7, 27, 90, 91 and 139 have **not been read by Linux yet**. A wrong conclusion would show as
  a restart when `/sys/kernel/debug/gpio` is read. Test: `docs/linux-runbook-board-v2-2026-12-27.md`.
- In the full and the fallback device tree for the next kernel; `-39` still has the 15. The build
  refuses any other list.
