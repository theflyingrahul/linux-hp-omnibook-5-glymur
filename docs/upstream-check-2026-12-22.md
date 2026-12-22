# Upstream check, 2026-12-22

The check before kernel `-32`. What the base move changes in our series is
in `patches/README.md` ("Kernel `-32`"). This note covers what was posted or
accepted since 2026-12-15 and what it means for this laptop.

Sources: qcom-next `04b1f42c4d2d` (`qcom-next-7.4-rc7-20261221`), mainline
`c912c0c963de` (v7.4 was tagged on 2026-12-20; the 7.5 merge window is
open), linux-next `next-20261221`, the Linux MSM laptops tree
(`bff2ab7410`, 2026-11-23) and Patchwork.

## In the new base

About 1,320 commits with new subjects. The ones that touch this laptop:

- **GPU:** Mahua gets its own OPP table instead of Glymur's (bandwidth and
  ACD values, `2848dffd7118`), and the remaining speed bins
  (`5bf4343572bc`). Both FROMLIST.
- **USB3 PHY:** the Glymur PLL bias and power-state values
  (`38f89b1ebd88`), a candidate in the check of 2026-12-15. HP's USB-A
  values are still written on top.
- **USB-C repeaters (SMB2370):** reset at init and host programming before
  the port powers up, for devices attached at boot (`0c405bde472c`), and a
  babble timer on V2 silicon (`64e330f88bc5`).
- **USB suspend:** the USB GDSCs keep their state (`39477c344da4`), and
  newer versions of the QMP PHY suspend callbacks.
- **Wi-Fi:** a fix for MLO handshake timeouts on the QCC2072
  (`169ecb6f5777`).
- **ADSP:** missing SMMU stream IDs (`a3c57e550915`).
- **Battery manager:** multi-port USB-C supplies (`5906481cc41c`) and an
  optional `qcom,battmgr-interfaces` property (`8f0b0feaa0da`); without the
  property nothing changes. The presence query is still there
  (`7b9a5e245113`), so our revert stays.

## Speakers: a posted fix for the same fault

Luke Macken's "soundwire: qcom: wait for the link to stop before gating the
clock" (v3, 2026-12-04, no maintainer review yet) describes this laptop's
fault on the other Mahua laptop, the ThinkPad T14s Gen 7: the same
controller (`6c80000`, v3.1.0), its clock from the WSA macro, `SWR bus clsh
detected` and `wsa884x` parity errors, and silent speakers when playback
starts after a runtime suspend. The driver gates the clock while the frame
generator can still be running. There, 34 of 120 tries were silent before
the change and none after.

That fits `-31`'s table (`docs/runbook-results-31-2026-12-17.md`): the
clashes came when the audio stack opened or reconfigured the speakers. Taken
as `backports/0115`. `check-speaker-cycle.sh` repeats the failing step.

## Not taken yet

| Patch | Bears on | Why it waits |
| --- | --- | --- |
| Ajay Kumar Nandam, "soundwire: qcom: Recover the link across an audio DSP restart" (4 patches, 2026-12-14) | the amplifiers staying off after a clash: the same `write overflow` and `-61` | it recovers from a clash, `0115` should prevent it; together they could not be told apart. Does not apply to qcom-next as is |
| Gopi Kanala, "ASoC: SDCA: support hardware jack detection on WCD9378" (2 patches, 2026-12-05) | jack detection (`GE 35`) and the `MAX_RETRY on alert read` storm: the cascade bit latches on this codec | needs porting, and the SDCA maintainer asked for another design; for a test-tree build |
| Srinivas Kandagatla, WSA speaker protection (v6, 25 patches, 2026-12-16) | the capped speaker volume (#3) | a large port, and it needs a topology with the protection modules |
| Troels Vognbjerg, "glymur: Fix PDC extended SPI mapping" (one line, reviewed) | the lid on linux-next: GPIO 92 is PDC pin 182, inside the corrected range | qcom-next's PDC driver has no extended-SPI handling; for the next linux-next test kernel |
| Nabige Aala, Glymur DP PHY (v9, 10 patches) | external displays | they work; does not apply to qcom-next as is |
| Dmitry Baryshkov, Iris decoder crashes (v2, 26 patches) | H.264 decoding | mostly older firmware generations; our error `0x4000003` is not described |

Nothing found describes the freeze in long suspends on battery.
