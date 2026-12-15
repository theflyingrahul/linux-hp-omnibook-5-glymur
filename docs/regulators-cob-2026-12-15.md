# PMIC rails from the common Glymur grid, 2026-12-15

## What changed

Konrad Dybcio's "Consolidate Glymur CoB power grid" (linux-next
`6fdce1f4a1`, 2026-11-09) adds `glymur-cob.dtsi`. It declares the RPMh
regulators of the PMICs that feed on-SoC peripherals (PMH0101 `B_E0`,
PMCX0102 `C_E1`, PMH0110 `F_E0`/`F_E1`/`H_E0`), wires them to the PCIe, USB,
UFS, eDP and TCSR reference supplies and the SMB2370 repeaters, and includes
`pmk8850.dtsi` and `smb2370.dtsi`. `mahua.dtsi` includes it, so every Mahua
board gets these rails without declaring them.

qcom-next carries the same file (identical apart from two PMIC temperature
alarms and three PCIe `vdda-refgen` supplies) and `mahua.dtsi` includes it
from `c6989d230fe6` (kernel `-25`) on. **So the device trees of `-25`, `-26`
and `-27` have Linux-controlled RPMh rails for the PHYs, which no earlier
kernel had.** Our daily tree's own `regulators-0` node (LDO7, LDO15, LDO18
of `B_E0`) merges into the common one. `-25` was never booted. `-26` was, four times on 2026-11-22, on its test
and A/V trees (`docs/runbook-results-26-2026-11-22.md`). Input, display,
GPU, USB and charging worked with these rails, and suspend reached CX,
AOSS and DDR sleep for the first time. The `-25` notes did not mention the
change.

## Against HP's votes

HP's ACPI power tables (`docs/pep-power-tables-2026-09-26.md`; 888 rail votes,
here the highest enabled voltage per rail across all 38 devices) compared
with the common grid:

| Rail | Common grid | HP's votes | Consumers in HP's tables | Linux consumer in our DTBs |
|---|---|---|---|---|
| LDO1_B_E0 | 1.800 V | none in PEP; 1.800 V in HP's audio power files | microphones | VA macro mic bias |
| LDO7_B_E0 | 3.072 V | 3.072 V | all USB ports | repeaters (always on, ours) |
| LDO10_B_E0 | 1.800 V | 1.800 V | SAR1, SAR2 | none |
| LDO11_B_E0 | 1.200 V | none | — | none |
| LDO15_B_E0 | 1.800 V | 1.800 V | GPU0, USB | speakers, repeaters (always on) |
| LDO18_B_E0 | 1.200 V | 1.200 V | GPU0, SDC2 | speakers (always on) |
| LDO1_C_E1 | 0.912 V | 0.912 V | PCIe, GPU0, UFS, USB2 | PCIe4 PHY |
| LDO2_C_E1 | 1.216 V | 1.200 V | PCI3, PCI7 | none |
| LDO3_C_E1 | 0.952 V | 0.936 V | PCI3, PCI7 | none |
| LDO4_C_E1 | 0.912 V | 0.912 V | GPU0, USB2 | USB-A PHYs |
| LDO2_F_E0 | 0.944 V | **0.936 V** | GPU0, PCI5, USB0/1 | PCIe5 (NVMe) PHY, USB-C PHY refgen |
| LDO3_F_E0 | 0.912 V | 0.912 V | GPU0, PCI5, USB0/1 | USB-C PHYs |
| SMPS9_F_E0 | 1.904 V | none | — | none |
| LDO1_F_E1 | 0.904 V | 0.880, 0.904 V | GPU0, PCIe, UFS, USB | TCSR references |
| LDO2_F_E1 | 0.880 V | 0.880 V | GPU0, PCIe, UFS, USB2 | eDP PHY, TCSR references |
| LDO4_F_E1 | 1.200 V | 1.200 V | GPU0, PCIe, UFS, USB | eDP, PCIe4 and USB-A PHYs, TCSR |
| LDO1_H_E0 | 0.936 V | 0.936 V | USB1 | USB-C PHY |
| LDO2_H_E0 | 0.880 V | 0.880 V | USB3, USB4 | camera's USB 2 PHY, TCSR references |
| LDO3_H_E0 | 1.800 V | none | — | none |
| LDO4_H_E0 | 1.200 V | 1.200 V | PCI5, USB | camera, USB-C and PCIe5 PHYs |

Thirteen rails match. Two are above HP's vote, LDO2_C_E1 and LDO3_C_E1, but
only PCIe3, which this laptop leaves off, uses them, so Linux never enables
them. One differs on an enabled path: LDO2_F_E0, 0.944 V against HP's
0.936 V, on the NVMe PHY and the USB-C PHYs' reference. From `-27` the daily
device tree (and so every tree that includes it) sets it to HP's 0.936 V.

LDO1_B_E0 has no vote in HP's PEP tables, but HP's audio driver packages
vote it: `ACDResources.bin` and `ASCDResources.bin` hold LDO1_B at 1.8 V for
the microphone bias (`docs/audio-headset-path-2026-10-17.md`). The common
grid's 1.8 V for the VA macro's `vdd-micb` matches.

**Later the same day (`docs/dt-audit-2026-12-15.md`):** the grid gives each
rail only the consumers Linux describes, so a rail goes off when they idle,
even if HP's tables keep it on for another running device. Examples are the
display on LDO1_C, LDO4_C, LDO2_F_E0 and LDO3_F, NVMe on LDO3_F, and USB-A
on LDO7_B. Following the project's rule for shared rails, the daily tree and
the upstream form keep every rail with more than one HP user always on:
LDO1_C, LDO1_F, LDO2_F_E0, LDO2_F_E1, LDO3_F, LDO4_C, LDO4_F and LDO4_H,
besides LDO7_B, LDO15_B and LDO18_B.

## For the next boot

Check that the NVMe, both USB-C ports, USB-A, Wi-Fi, the panel and the
microphones still work, and record `/sys/kernel/debug/regulator/` (the
`regulator_summary`). The boot report should log it from now on. This is
the regulator set the upstream board device tree inherits.
