# Upstream check, 2026-12-23

A day after `docs/upstream-check-2026-12-22.md`, before kernel `-33`.

Sources: qcom-next `36a13cf6e949` (`qcom-next-7.4-20261222`), mainline
`204d9a6203` (2026-12-22, 7.5 merge window), linux-next (still
`next-20261221`), the Linux MSM laptops tree (unchanged since 2026-11-23),
Patchwork from 2026-12-20, Mesa and linux-firmware.

- **qcom-next** moved from 7.4-rc7 to final 7.4: about 400 mainline fixes,
  and one revert for another board. It has no new Qualcomm patches for this
  laptop. One change touches a driver we use, the LPASS pin controller
  (`c871c47ef4a3`), and only for boards that reserve LPASS pins; ours does not.
- **Mainline** took about 12,100 commits. The ones in our drivers were all in
  `next-20261221`.
- **linux-firmware and Mesa** have nothing specific to this laptop.

## Taken into `-33`

| Patch | State | Why |
| --- | --- | --- |
| Loïc Minier, "drm/msm/dp: read eDP sink caps from .atomic_pre_enable()" (`d67a92da1c`, `backports/0116`) | mainline | The driver chooses the panel's bits per pixel before it has read the link's capabilities, so the first enable falls back to 18. Our logs of 2026-09-29 show it: `bpp = 24`, `updated bpp = 18`. The panel needs 3.59 Gb/s at 24 bpp (149.761 MHz) and its link carries 4.32 Gb/s (2 lanes at 2.7 Gb/s) |
| Anuj Tripathi, "arm64: dts: qcom: mahua: Fix GPUSS 2-4 thermal zones" (`backports/0117`) | posted 2026-12-22 | `gpuss-2`, `-3` and `-4` had a `hot` trip and a shutdown at 115 °C, but nothing that slows the GPU. The other GPU zones do throttle at 95 °C. The 1.35 GHz cap was dropped in `-28` |
| Perry Dale, "ASoC: qcom: q6apm-dai: queue playback buffers only while the graph runs" (`a81d29df13`, `backports/0118`) | mainline, stable | After a stop, a move of the application pointer queues every period since the stream began and the DSP stops answering. qcom-next has the faulty code. Our logs do not show its message (`Error queuing playback buffer`) |
| Brian Norris, "ASoC: codecs: wsa884x: Avoid dev_get_regmap() in runtime PM callbacks" (v2, `backports/0119`) | posted 2026-12-19 | A NULL dereference when the driver is unbound. Our driver sets its data before it enables runtime PM, as the fix needs |

## Still waiting

The table of 2026-12-22 stands: SoundWire recovery, WCD9378 jack detection,
speaker protection, the PDC fix (linux-next only), the DP PHY series and the
Iris decoder series have no newer version. Luke Macken's SoundWire fix
(`backports/0115`) is not accepted yet; the owner of a Zenbook A16 reports the
same bus clash and plans to test it.
