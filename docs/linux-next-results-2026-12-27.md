# linux-next with the upstream device tree: results, December 27, 2026

`7.4.0-next-20261221-glymur-n3`, boot `10320fa5`, on battery. **It starts to the desktop**; `-n1`
had stayed black. Logs: `captures/2026-12-27-k38/linux-next/`. Checks from `docs/linux-runbook-next-2026-12-17.md`:

| # | Check | Result |
| --- | --- | --- |
| 1 | Basics | no UBSAN, Oops, BUG or WARNING; no deferred device. Panel 1920x1200, backlight, keyboard, touchpad, touchscreen are there, the lid switch reports both ways. **Not reported:** brightness keys, touch, the screen after blanking |
| 2 | GPU | pass: Adreno X2-85, glmark2 16322, clock up to 1.7 GHz |
| 3 | Battery | `present` 1, discharging, 88 %. **Not reported:** charger in and out |
| 4 | USB | the USB-A port runs the boot stick at 5 Gb/s. By hand: hub, stick and receiver work through the hub; the receiver alone does not |
| 5 | DisplayPort | **no picture on either port**, see below |
| 6 | Clock | pass: `rtc-pm8xxx` set the system clock at start, 3 s from network time |
| 7 | Wi-Fi, NVMe, camera | pass: 27 MB/s; PCIe 4.0 x4, 1.7 GB/s; 30 and 15 frames a second |
| 8 | Sound | the card, both amplifiers and both microphones are there; the microphones record, the speakers play (owner). The desktop had no sound at first, see below |
| 9 | EC | pass: fan, four thermistors, both LEDs, four thermal zones; writing the keyboard backlight is refused as intended. By hand: F5, F6 and F9 work |
| 10 | Shut down | done by the owner after these notes; not yet confirmed |

- **No Bluetooth**, on purpose: the upstream tree has no node for it, as linux-next has no
  accepted binding for the QCC2072's Bluetooth. The patch must not claim it.
- **"Dummy Output" was our sound profile, not the kernel.** It offered the headset although this
  tree has none, one stream failed to open, and PipeWire dropped the whole profile. The profile
  now looks for the headset's codec. This concerned the fallback device tree as well.
- CPU speeds: `scmi` with two policies, as on our kernels.
- `CMD timeout for [1001021]` once at 8.2 s is the readiness question at the DSP's start.

## By hand, first round

| Item | Result | Cause |
| --- | --- | --- |
| Receiver (full speed) plugged in directly | fails on both USB-C ports and USB-A: taken for a low-speed device, `error -71`. Behind the hub it works | **probably missing fixes in linux-next.** The repeaters and their 3.07 V rail are on. The base of our kernels has, and linux-next lacks: the M31 PHY's SE0 time-out, the repeater's reset at init, its longer wait and its babble timer. On `-38` the same receiver works plugged in directly |
| Monitor, both ports | no picture, see below | **most likely the combo PHY's DisplayPort settings in linux-next**, not the device tree |
| Lid | the switch is seen (closed and opened); no sleep | expected: sleep was still masked from the failed test on `-38` |
| F6 and F9 LEDs | not testable without sound; **pass** after the fix and a new login | the sound profile, fixed |
| F5 held | the first press showed no message, also on `-38`; four later ones all did, and each changed the time-out at once | open; not a matter of the device tree. To be watched from the first press after a start |

## The monitor, second round with DRM messages on

On each port, with the hub's HDMI: the plug is reported, the DisplayPort capabilities and the
EDID are read, link training passes at 2 lanes of 5.4 Gb/s (four times, no failure), the stream
of 1600x900 starts and the controller says "mainlink READY". No error follows, and the monitor
stays dark. The connectors, the orientation, the lanes and the AUX channel of the device tree
therefore work.

What differs from our kernels, where the hub and monitor work, is the PHY driver: in
qcom-next most of the DisplayPort PLL and driver values for Glymur are others (spread
spectrum, voltage comparator, transmitter). They are in Qualcomm's "Glymur DP PHY" series
(Nabige Aala), posted and not in linux-next. HP's EliteBook X G2q names the same series as
needed for DisplayPort. **Not proven:** linux-next with that series was not tried.

The patch text can say that DisplayPort needs that series, as the EliteBook's does. It must not
claim a picture or directly plugged full-speed devices as tested on plain linux-next.
