# Results on kernel -38, part 1: what runs unattended, December 27, 2026

Runbook: `docs/linux-runbook-38-2026-12-27.md`. First boots of `7.4.0-glymur-38`, one full
device tree, on the charger, no sleep yet. The steps that need a person (`dp`, `headset`,
`sleep`, `key`, `power`, `connected`) are still to do.

Logs: `captures/2026-12-27-k38/`.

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

# Part 2: HDMI sound and the headset, 14:07 to 14:12

## HDMI / DisplayPort sound: works on both USB-C ports

The tone was heard on both, the jack controls went on and off with the cable, and the second
port worked after the cable was pulled from the first while it played. The script said "FAIL"
for two reasons:

- three old messages: from streams opened with no monitor connected, one in the step's first run;
- one new one, `audio comp timeout`, when a monitor was unplugged during playback. No effect
  seen: display and sound worked afterwards.

The step now counts only messages from its own time.

**Does it crash?** Looked for because of a doubt, and not found: PipeWire has run since the
login without a restart, no crash report, no DSP restart. A stream of Firefox to the monitor
advanced by exactly 48,000 samples a second over 20 s, with 0 errors counted by PipeWire.
Two things that may look like one:

- when the monitor is unplugged during playback, the picture is set up anew and the sound moves
  to the internal speakers, at their own volume;
- playing to the output with no monitor connected fails (`snd_pcm_start: Invalid argument`).

Both outputs are now called just "HDMI / DisplayPort"; only the connected one is offered.

## Headset: the cause of the missing jack events

At the first plug-in the codec **does** report the jack: `SDCA_INT1` (`0x58`) goes from `0x48`
to `0x58`, bit 4 being "GE 35 Detected Mode", and `DP0_INT` shows the cascade bit (`0x08`).
From then on nothing changes, plugged in or not. The jack stays "off", its interrupt has been
handled 0 times, and "MAX_RETRY on alert read" repeats 13 times a second until a restart.

`sdw_handle_slave_alerts()` (`drivers/soundwire/bus.c`, lines 1696 and 1836 of our base, the
same in mainline today) looks at the cascade bit only `if (slave->id.class_id)`. **This codec
reports class 0** (`sdw:m0217p0110v02c00`), so the bit is ignored:

- the jack's interrupt handler is never called;
- neither is the codec's callback, so `backports/0152`, which clears the latched bit there,
  has never had any effect on this laptop.

Seen on the bus during the flood (1.5 s, 203 rounds): `0x00` read exactly twice a round, by the
port 0 handler alone, and written back with 0, never `0x08`; `0x58` never read; the callback
called 0 times.

**For the next kernel:** `patches/kernel/drafts/0012`, a proposal, not built: a flag in
`sdw_slave_prop`, set by the codec's driver, is tested beside `class_id` in both places. Whether unplugging and the kind of headset are then right can only be seen after
that. The sound of the headset was **not** tested: `test-38.sh` still held the steps of `-37`,
which replaced its new ones. They are removed.

# Part 3: sleep, 14:24 to 14:35

**No real sleep yet: both tries ended in the practice sleeps.**

1. **14:24, boot stick plugged in:** after the first practice sleep the stick stopped answering
   (`error -71`, reset again and again). The second was refused after 20 s, because
   `udev-worker` was stuck reading it.
2. **14:28, nothing on USB:** three passed; in the fourth the audio DSP stopped answering
   (`CMD timeout for [1001004]`, closing a graph, while the programs were being frozen). The
   script then masks sleep, so `key` and `connected` could only fail.

## The audio DSP stops answering, and not only around sleeps

Three stalls are on record since `-36`:

| Boot | First command without an answer | What was going on |
| --- | --- | --- |
| `930e279d`, `-36` | `1001004`, close | practice sleep 4 of `check-suspend.sh` |
| `9bd42a24`, `-38` | `1001004`, close | practice sleep 4 of `check-suspend.sh` |
| `41b476ff`, `-38` | `1001002`, start, speakers | **no sleep:** the volume was changed at 14:50:20, GNOME played its short sound |

In the third the sleep test began 13 s later, found the DSP dead and blamed the sleep. The
boot had 62 practice sleeps behind it, the last one 106 s before; opening and preparing the stream was
still answered.

What was ruled out or found on the way:

- **The new HDMI and headset streams:** 24 practice sleeps each with and without them, pauses of
  4.6 to 5.4 s, no stall in either. Too few to exclude a rare effect.
- **The switch to a text console:** `check-suspend.sh` turned `console_suspend` off, which makes
  the kernel switch at every sleep (`pm_vt_switch()`), so the desktop loses its sound card on
  the way in. Both stalls in sleeps had that. It may make them more likely, but **it is not the
  cause**: the third had none. The script no longer does it.
- `check-dsp-stall.sh` had none in more than 280 rounds on `-36` and `-37`.

**The cause is open.** Whether `-38` is worse than `-37` is not proven either: two stalls in one
afternoon, none seen on `-37`. New in `-38` on this path: the amplifiers' start and stop order
(`backports/0171`), the amplifiers' feedback in the daily device tree, the larger topology.
The next question for the Windows side is what the DSP waits for in a graph start or close.

The scripts now check the DSP before the sleep test, and `test-38.sh` runs it with audio off.

The Wi-Fi firmware stayed up in all four (0 s to come back), and the drivers resumed in 0.7 s.

## Power on battery: measured with the DSP dead, to be repeated

| State | Battery |
| --- | --- |
| idle, darkest | 3.51 W |
| idle, Wi-Fi off | 1.87 W |
| idle, brightest | 2.44 W |
| full load, 12 threads | 34.4 W |

The brightest screen taking less than the darkest shows that the figures are not reliable.
Under full load the clusters ran at 3.1 and 3.4 GHz, the speeds the firmware sets at the start:
Linux cannot raise them until a driver uses Windows' registers (part 1).

# Part 4: real sleeps, 15:32 to 15:39, with sound off

Boot `07462655`, nothing on USB, on battery. **Five practice and five real sleeps, all came back;
no stall, no freeze, and sound works afterwards.** The script still says FAIL, because the last
sleep ended by itself after 35 s.

| Sleep | Asleep | Ended by | Programs run again after | Lowest state (CXSD) |
| --- | --- | --- | --- | --- |
| key 1 to 3 | 45, 23, 25 s | a held key, each time | 0.9 s | 44, 22, 24 s |
| lid | 83 s | the lid | 0.9 s | 82 s |
| battery | 35 s | **Wi-Fi** | 0.9 s | 34 s |

- **Waking is fast now:** 0.9 s against 4 to 7 s on `-37`; Wi-Fi is back 2 to 3 s after the wake.
- **The lowest state:** all but about 1 s of each sleep, whatever its length (98.5 % of the longest),
  against 93 % before. So the 5 s rhythm of the charger firmware seems to be gone. A long sleep
  has to confirm it.
- **Power asleep: still not measured.** These sleeps are too short for the battery's gauge.

## Why Wi-Fi woke it

The kernel now logs the reason: **`WOW_REASON_PAGE_FAULT` (58)**, with 32 bytes of data that were
not kept. No packet from the network did it. By its name the Wi-Fi firmware needed memory that it
keeps in the laptop's RAM, and that needs the laptop awake. `ath12k` only logs this reason.

Before this sleep the firmware refused three times to go to sleep ("htc suspend not complete").
That alone does not predict it: before key 3 it refused five times, and that sleep held.

For the Windows side: does Windows' driver get this wake too, and what does it do, give the
firmware the memory before the sleep, or serve it and sleep again?

## The receiver plugged in directly

Works on `-38`: found at full speed at the first try all three times, no `error -71`. The same
receiver fails on linux-next on every port, so the device tree is not the reason there.

## Everything plugged in, 15:51

Hub with monitor, stick, card reader, receiver and a USB sound device, an iPhone on the other port,
the boot stick; on battery.

- **Awake: 16.2 W,** no errors in 40 s. The counter of the port with the phone and hub side shows
  10.9 W of it (`usb2`), most likely the phone charging.
- **One sleep: everything came back,** all USB devices, the monitor and the network, with no error.
  It lasted only 2 s, though the drivers went through the whole way down and up.
- **What woke it was the lid being closed** (`pm_wakeup_irq` 166, the lid's switch). The script
  started the sleep at Enter and asked for the lid afterwards. The same happens in daily use if the
  lid is closed just after choosing "Suspend" in the menu. `check-power.sh` now waits for the lid to
  start the sleep, and names the interrupt that ended it.
- A long sleep with everything plugged in is still not measured.
