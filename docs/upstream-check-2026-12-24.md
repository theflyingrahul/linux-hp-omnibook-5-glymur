# Upstream check, 2026-12-24

A day after `docs/upstream-check-2026-12-23.md`, and after `-33`'s results
(`docs/runbook-results-33-2026-12-24.md`), before kernel `-34`.

Sources: qcom-next `5a9ce56b5150` (`qcom-next-7.4-20261224`), mainline
`19ccdec18f` (7.5 merge window), linux-next (still `next-20261221`), the
Linux MSM laptops tree (unchanged since 2026-11-23), Patchwork, Mesa and
linux-firmware.

- **qcom-next** is still final 7.4. The changes are camera and Nord work, plus
  a new version of the Wi-Fi link-speed series, which is turned on for the
  WCN7850 only. Its eDP PHY rework for Nord moved the code around
  `backports/0001`, which was placed again by hand with the same lines.
- **Mainline** took about 2,770 commits. The fixes for our drivers are below.
- **linux-firmware, Mesa:** nothing specific to this laptop.

## Taken into `-34`

| Patch | State | Why |
| --- | --- | --- |
| Krishna Chaitanya Chundru, "PCI: qcom: Skip ASPM enablement walk on resume" (`82a0d4c27c`, `backports/0120`) | mainline | The PCIe driver turns link power saving on for the Wi-Fi card before the card's own state is restored. `ath12k` turns it off while the firmware loads because it gets in the way of reaching mission mode, the step that failed on `-33`. Whether this caused the failure is not known |
| Manivannan Sadhasivam, "PCI: dwc: Skip suspend if the 'pci->suspended' flag is set" (`f94f6317d3`, `0121`) | mainline, stable | an error path of the same code |
| Ian Rogers, "bus: mhi: host: Fix uninitialized status handling on BHI/BHIe read errors" (`ca50a63977`, `0122`) | mainline | the Wi-Fi firmware loader could act on a value it had not read |
| Hungyu Lin, "power: supply: qcom_battmgr: return charge threshold write errors" (`ffce9bb777`, `0123`) | mainline, stable | a failed write reported success |
| Vladimir Zapolskiy, "wifi: ath12k: Unprepare MHI on power up failure" (v2, `0124`) | posted 2026-10-31 | after one failed start, every later start failed |
| Vladyslav Tymoshchuk, "wifi: ath12k: recover from a firmware crash during resume", patches 1, 2 and 4 (`0125` to `0127`) | posted 2026-11-12 | interrupts stay masked after a recovery in resume; resume waits 20 s for a reset that cannot finish there; a crash in a failed scan. Patch 3 is left out: qcom-next already keeps the thermal devices registered |
| Ours: "wifi: ath12k: recover when the firmware does not start in resume" (`0128`) | not posted | two tries of 5 s in resume, then recovery in the background. It replaces `drafts/0120`, which left Wi-Fi off until a reboot |
| Ours: "wifi: ath12k: let Wi-Fi start again after a failed firmware recovery" (`0129`) | not posted | after a recovery that failed, every join timed out until a reboot |

Later the same evening Qualcomm tagged `qcom-next-7.4-20261224.1`
(`8f886faff6c7`), and `-34` was rebuilt on it. It reworks how `ath12k` maps
received frames to links, QCC2072 included, and adds display and `ath11k`
changes. The series applies unchanged.

## Looked at and left out

| Patch | Why |
| --- | --- |
| Konrad Dybcio, "irqchip/qcom-pdc: Handle ESPIs in qcom,pdc-ranges" (`d793f53466`, mainline) | It would remove the `SPI 4115 out of range` boot warning, but alone it breaks the lid: it needs Troels Vognbjerg's device-tree patch, reviewed and not merged |
| Abel Vesa, "qcom_battmgr: Fix pmic_glink client use-after-free on unbind" (`4f9bf356cb`, mainline) | only on unbind, and qcom-next's driver has a second client to handle |
| "PCI: qcom: Implement shutdown() callback" (`9cd19641fa`, mainline) | the end of a longer series; no shutdown fault here |
| Xu Yang, "usb: dwc3: wait for the port to leave RxDetect before xHCI reset" (v4, acked) | on a resume path that our wake-capable ports do not take |
| Tapas Rana, "qmp-usb: route autonomous-mode clamp through PCS_AON" | already in qcom-next, and for another PHY type than USB-A's here |
| Jagadeesh Kona, USB and PCIe power domains across suspend (v2, reviewed) | nine patches over clocks, USB, PHYs and PCIe; wait for it to be merged |
| Vladyslav Tymoshchuk, `pmic_glink` and UCSI work during suspend (v4, v1) | posted; a candidate if USB-C misbehaves after a resume |
| Yongxing Mou, "drm/msm/dp: power down the sink before turning off the link" | posted 2026-12-23; for wake-ups by an external monitor, does not apply as is |

No fix was found for the boot stick dropping off USB after a resume, or for
the external monitor's `DP display prepare failed, rc=-107` (the driver did not
see a monitor as plugged when the desktop came back).
