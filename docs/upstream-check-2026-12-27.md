# Upstream check, 2026-12-27

Before `-38` goes out. Sources: the trees below, and every patch posted since December 24
to the lists for Qualcomm, audio, Wi-Fi, PCI, USB, media, power, input, PHY and clocks.

| Tree | Now | Since the last check |
| --- | --- | --- |
| qcom-next | `8f886faff6c7` (2026-12-24) | not moved; `-38` is on it |
| mainline | `a79543c10b` (2026-12-24, 7.5 merge window) | moved; no `v7.5-rc1` yet |
| linux-next | `next-20261221` | not moved |
| Linux MSM laptops | `topic/glymur-laptops` of 2026-11-02 | not moved |

Mainline's new commits in our drivers are nearly all for other chips. Of the 35 that
qcom-next lacks, none is needed here. 32 of the patches we carry are by now in mainline or
linux-next and will drop out with the next base.

## Taken into `-38`

| Patch | Why |
| --- | --- |
| Gianfranco Mariotti, "drm/msm/dp: synchronize HPD IRQ before runtime PM put in hpd_disable" (15126550) | two deadlocks when a monitor goes away; the sound test pulls the cable |
| Liviu Nicoara, "phy: qcom: qmp-combo: drop stale pipe_clk disable" (15126179) | a clock released twice when the USB-C PHY does not start |

## Seen and left

| Patch | Why |
| --- | --- |
| Mariotti, rest of the DisplayPort series (15126546 to 15126566) | rewrites the code that our `upstream/qcom-next/0016` fixes, and solves the same leaked power reference. Take it instead of ours once it is reviewed |
| Nicoara, "pmic_glink_altmode: synchronize port state" (15125269) | does not apply to qcom-next; no such fault seen |
| Dmitry Baryshkov, 35 patches that merge the alternate-mode driver into UCSI (15127377 on) | large and new; USB-C works |
| Baryshkov, "fastrpc: Sync mapped buffers" (15128467); Miranda, "fastrpc: do not use the DMA API after the channel is removed" (15125207) | neither applies to qcom-next. The second matters if the NPU's DSP is ever stopped |
| Xin Liu, "qcom-memlat: Forward the min/max frequency limits" (15125926) | RFC; would allow a floor for memory speed |
| Christopher Griffin, "ath12k: reconnect the stations of an AP" (15128465) | access points only |
