# Results of Kernel -37, December 27, 2026

Runbook: `docs/linux-runbook-37-2026-12-26.md`. First boot: the **pin-test
tree** (the daily tree with a short list of reserved GPIOs), on battery, 0 sleeps at
the start. Second boot: the test tree, for `video`.

| Step | Result |
| --- | --- |
| `pins` | **PASS:** boots, 337 pins visible, no errors, nothing deferred |
| `touchpad` | **PASS:** libinput reports `dwt activated` for the touchpad and keyboard; GNOME's switch is on |
| `clock` | **FAIL:** 4 of 6 speeds not followed, 100 s after a fresh boot and on the charger |
| `rounds` | 30 of 30, no DSP stall, none refused. **Speakers pass in a second run**, see below |
| EC, `--auto` | **PASS** after the 30 practice rounds, not after real sleeps |
| `video` (test tree) | **PASS:** the encoder needs no buffer option any more, see below |
| `sleep`, `ec`, `headset` | to do |

**Wi-Fi in resume:** the first start failed in 12 of 65 rounds (5 of 30, 0 of 5, 7 of
30), about as often as on `-36` (13 of 75). A second or third start always worked:
14 failed starts in all, no full reset.

## CPU speed: cluster 0 follows messages, not the fast channel

Neither the suspends nor the battery is the cause: a fresh boot and the charger both
gave cores 0-5 at 3.09 GHz and 6-11 at 3.45 to 3.48 GHz, whatever was asked. Measured
with the cycle counter; the firmware's own reading agrees.

`scmi-cpufreq` writes levels to the SCMI fast channel, with a doorbell. It writes the
right ones (18 of 0-18 for 3417 MHz, `scmi_fc_call`). The same command sent as a
normal message (`PERF_LEVEL_SET`, through SCMI raw mode, polled):

| Asked | Cores 0-5, fast channel | Cores 0-5, message | Cores 6-11, either way |
| --- | --- | --- | --- |
| 902 MHz | not followed | **920 MHz** | about 3465 MHz |
| 2073 / 2208 MHz | not followed | **2095 MHz** | about 3470 MHz |
| 3417 / 4032 MHz | not followed | **3447 MHz** | about 3465 MHz |

- Cluster 0 keeps the last speed set by message; the fast channel does not change it
  before or after. So its clock can be controlled, lower and higher than now.
- Cluster 1 answers "success" to messages and does nothing. Cause unknown.
- `PERF_LIMITS_GET` allows the whole range on both. `PERF_LEVEL_GET` by message always
  returns 0.
- `-34` had measured only the top speeds: nothing shows that lower requests ever
  worked through the fast channel.

**For `-38`:** make the driver skip the level fast channel here and use messages, then
look at cluster 1. To check first: whether the doorbell's address and mask, which the
firmware gives (`0x19980118`/`0x1998011c`, `0x1a980118`/`0x1a98011c`, mask 0xf), are
right for Mahua, and what upstream does on Glymur. Cost: a message is slower and cannot
be used for fast switching. Cluster 0 was put back to level 16, its level at boot.

## Speakers: pops and "Dummy Output"

The owner heard several pops during the rounds. The test opened the speakers about
60 times with digital silence. The amplifiers switching on and off is the likely
cause, not confirmed. The kernel logged no amplifier error, and the owner found the
sound alright afterwards.

In round 12 the desktop wanted the speakers while the test held them
(`Device or resource busy`), and dropped them until the card's profile was
reloaded. `check-speaker-cycle.sh` then played to the dummy output and reported
0 bad tries: **that result does not count.** The valid run is below.

Changed in the scripts: `rounds` no longer opens a stream in its sleeps;
`check-dsp-stall.sh --silence` sets the volume to 10 % meanwhile, and puts back
speakers the desktop has dropped; `check-speaker-cycle.sh` plays at 25 % at most and
refuses to run on another output. The last versions are checked for syntax only.

**The pops are not to be provoked again** (the owner's decision). The next step is
HP's Windows drivers: `docs/windows-speaker-pop-brief-2026-12-27.md`. Logs:
`captures/2026-12-27-k36-k37/`.

## Audio tests afterwards

- **Both speakers and both microphones work.** A pulsed quiet 3137 Hz tone rose 16 to
  29 dB above its pauses, left and right, in both microphones.
- **The speakers are balanced.** At eight pitches from 611 to 8513 Hz, twice, right
  minus left averaged -2.9 to +1.8 dB. Single pitches differ by up to 17 dB, from
  reflections, so one pitch says nothing about balance.
- **5 more practice sleeps** ran while Firefox and the sound settings held the speakers
  and microphones open: no stall, the output stayed, no error in the kernel log.
  The script's own silent stream could not open; it now says so.
- **Waking from power saving:** 3 of 3 with the SoundWire bus suspended before, and
  both microphones heard the tone.
- **30 rounds with a stream open in each**, volume 25 %: no stall, none refused, no
  clash or parity error, and the tone was heard by both microphones afterwards. With
  the first run, 60 such rounds in this boot; `-36` was silent after a boot with about
  180 sleeps, 60 of them like this. The fault did not come back; its cause is
  still inferred.
- **The pops:** four openings and closings at 25 % made no click the microphone could
  hear. The slider also sets the amplifier gain and was at 100 % (0 dB, the cap) when
  the owner heard them, and none were heard in the last 30 rounds at 25 %. Whatever
  the gain, it is a bug to fix: starting and stopping must be silent at every setting.
  Read in `wsa884x.c`: the amplifier is switched on and off when the stream starts and
  stops, with no wait for it to settle. A suspect only.
- **Not tested:** the headset, and the speakers after real sleeps.

## Video, test tree

`check-video-formats.py`, with core ID 4 and 2 as on `-36` but **without**
`diag_enc_arp_size`: 35 of 36 pass, no fault.

- **Decoding:** 23 of 23 identical to software: H.264, HEVC, VP9 and AV1, 720p to 4K,
  the last three also in 10-bit.
- **Encoding:** 12 of 13. H.264 and HEVC from 720p to 4K, constant bit rate, B-frames
  and baseline, 41.5 to 53.5 dB. So the driver's own buffer size
  (`upstream/qcom-next/0018`) works.
- **The failure, 320x240,** is the test's known fault from `-36`
  (`docs/video-encoder-works-2026-12-26.md`). Fixed; it passes now.
- `check-video.sh` first gave 24.4 dB. It compared a 25 fps stream with a 30 fps one
  and so the wrong frames; with one rate the same file has 52.5 dB. Fixed.
- With the default core ID every session still fails, as before.
- Speed, bit rate, programs and long runs: `docs/video-encoder-more-2026-12-27.md`.
