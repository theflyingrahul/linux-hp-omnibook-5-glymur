# Results on kernel -38, part 1: what runs unattended, December 27, 2026

Runbook: `docs/linux-runbook-38-2026-12-27.md`. First boots of `7.4.0-glymur-38`, one full
device tree, on the charger, no sleep yet. The steps that need a person (`dp`, `headset`,
`sleep`, `key`, `power`, `connected`) are still to do.

## No sound at all: a fault in the new sound profile

The desktop showed only "Dummy Output". The kernel, the sound card and the speakers' driver
came up; WirePlumber offered only "off" and "pro-audio", without the HiFi profile.

- PipeWire opens every stream of a profile once, with no device switched on, and drops the
  **whole** profile if one cannot be opened.
- The new HDMI and headset streams got their route only when their device was switched on. A
  stream without a route cannot be opened. Tried on streams 2 to 5: "Invalid argument" with
  the route off, opens with it on. The kernel log of the login has the same complaint about
  `MultiMedia5`.
- **Fix:** the routes are set for the whole profile, as in Qualcomm's own profiles
  (`HiFi.conf`). After a restart of WirePlumber the HiFi profile is back: speakers (default,
  25 %), microphones, both HDMI outputs, headphones and headset microphone, the last four
  "not available" with nothing plugged in. **Not listened to yet.**
- Playing to HDMI without a monitor fails in the DSP (`Failed to start APM port 104`, `129`).
  Expected; to be tried with a monitor.

## CPU speed: Windows' registers work

`check-pdp-table.py --try`, twice, the same both times:

| Cluster | Asked, MHz | Measured, MHz |
| --- | --- | --- |
| 0 | 355, 2073, 3417 | 368, 2090, 3440 |
| 1 | 355, 2841, 4723 | 366, 2862, 4645 to 4670 |

- Both clusters follow at once, over the whole range, on all cores measured. Linux's own
  requests still change nothing: 3.09 and 3.45 GHz whatever is asked.
- The table has 19 levels for cluster 0 (355 to 3417 MHz) and 21 for cluster 1 (355 to 4723).
  Linux's highest today is 4032 for cluster 1.
- **The registers cannot be read back:** they return `0xf` (once `0x0`) whatever was written.
  A driver has to remember what it asked for.
- **The script's "put back" was wrong because of that.** It wrote `0xf`, which is level 15, and
  left both clusters at 915 MHz. Linux could not bring them back. The speeds from before were
  restored by hand; the script now goes back to the level nearest to the measured speed.

## Video

- Decoder without any driver option: 90 of 90 pictures as in software. All 36 formats of
  `check-video-formats.py` pass, encoders included.
- **The encoder's lock-up is gone.** `iris-stop-test`, six cases that locked up `-37`, twice
  each: 12 of 12 end, every stop within 7 ms, and the next encode works. No firmware restart.
- `ffmpeg` at real-time speed: no hang, but 5 of 36 encodes of 3 s lost their last 4 to 7
  pictures. With `-num_capture_buffers 32`, 0 of 26 (12 of them 2 s long). `ffmpeg` has 4
  buffers by default and warned once that all were in use and packets may be dropped. So
  probably `ffmpeg`, not the driver; not proven, because no run with a loss was traced.
- `test-38.sh` failed all eight encodes at first through its own fault: `ffmpeg` crashes on
  720 lines (known), and cannot start an `.mkv` here. It now uses 736 lines and a raw file.

## Power saving while awake

- SSD link: L1 16,357 times and L1.2 2,270 times in 50 s.
- Wi-Fi link: L1.1 nearly always, L1.2 rarely (26,526 and 93 since the boot). So it does save
  power. The script counted only L1 and L1.2, which looked like a fault; it now shows all three.
- All USB controllers stay on, as described in `docs/device-power-2026-12-27.md`.
- No battery figure: the laptop was on the charger.

## The rest

| Item | Result |
| --- | --- |
| EC (`--auto`) | pass |
| NPU (`NPU_RPC=1`) | pass; the probe line fails as before |
| GPU monitor | 27 checks pass, 1 skipped (desktop too busy); with `--video` 11 of 12, "two decodes" showed only the first; two decodes by hand were both shown |
| More kinds of decoding (`dec-kinds`) | 36 of 37; interlaced H.264 is refused, as on `-37` |
| GPU speed, three short `glmark2` scenes | 21053, not comparable with earlier full runs |
| Cameras | 30 and 15 frames a second |
| SSD, Wi-Fi | reads back what was written; 35 MB/s |
| Wake-over-Wi-Fi setting | on, as installed |
| Failed services | `geoclue` only (timed out at start; starts at once by hand) |

## Night Light

Reported as not working. Off in the settings when looked at, with the schedule 20:00 to 6:00.

- Switched on at 14:03 with that schedule it does nothing: GNOME waits for 20:00.
- With a schedule for the whole day GNOME sends a warm table for 2700 K (blue at 35 %), the
  driver takes it (`GAMMA_LUT`, 1024 entries), and the table is switched on in the display
  hardware (register `0x17c0` of `dspp_0` is 1, also without Night Light).
- Whether the picture turns warm: only visible by eye, still to be answered.
- "Sunset to Sunrise" needs `geoclue`, which failed at this start.
