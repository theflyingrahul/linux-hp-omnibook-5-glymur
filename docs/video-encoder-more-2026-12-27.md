# Video: Speed, Every Encoder Option, More Kinds of Decoding, December 27, 2026

Kernel `-37`, test tree, `diag_core_id=4 diag_start_core_id=2`, no buffer option. After
`docs/video-encoder-works-2026-12-26.md`. **No fault, no lost frame in any of these.**
Source: 1080p and 4K test pictures with added noise, 8-bit NV12.

| Test | Result |
| --- | --- |
| Speed, 1080p | H.264 447, HEVC 461 frames a second, start included |
| Speed, 4K | H.264 228, HEVC 235 frames a second; 31 to 33 % of one CPU core, mostly copying |
| 4K HEVC, 9000 frames | 38 s, all there, the first 600 decode; hottest sensor 47 to 49 °C |
| 4, 8 and 16 encodes at once, 1080p | all frames, about 430 a second together |
| Killed in the middle, 10 times | the next encode is right |
| Constant bit rate 2, 8, 20 Mbit/s | 1.88 to 2.0, 7.8, 18.7 to 20.0 |
| Variable bit rate 2, 8, 20 | 2.0 to 3.0, 8.2 to 8.4, 19.8 to 20.6; only HEVC at 2 was 50 % over |
| Key frames | `video_gop_size` 29: every 30 frames; 0: every frame |
| Flip, rotate 90 and 180 | right, 37.7 dB as without |
| 96x96, 320x240, 1080x1920, both codecs | right |
| GStreamer `v4l2h264enc`, `v4l2h265enc`, 1080p | right, 36.9 dB; 8.3 and 8.4 Mbit/s for 8 |
| `ffmpeg`, both codecs, input padded to 1088 | all frames |

1080p at 20 Mbit/s gives about 38 dB. The noise sets that limit; clean pictures reach
41 to 53 dB (`docs/runbook-results-37-2026-12-27.md`).

**A trap in measuring:** `ffmpeg`'s `psnr` showed 24 dB for GStreamer's files. GStreamer
labels them BT.709, the raw source has no label, and `ffmpeg` converts the colours
first. Decode to raw NV12 and compare that.

320x240 in `check-video-formats.py` was the script's fault and is fixed.

## Every encoder option (`check-video-options.py enc-sweep`, `effects`)

231 settings of 57 controls, each at its limits and a middle value or at every menu
entry, H.264 and HEVC, 720p: **30 of 30 frames and above 25 dB every time.** The six
controls with the longest names were missed by the script's parser; three of them
were then tried (`frame_level_rate_control_enable`, `enable_h264_hierarchical_coding`
and the H.264 layers). Combinations were tried only where listed here.

A valid video does not mean the option did something. In the stream itself:

- **Only at constant bit rate:** slices by count or size, intra refresh, H.264 layers.
  In the default mode they are ignored without an error.
- **Work:** bit rate, all QP values and limits (B-frame QP only with B-frames), key
  frame distance, headers before each key frame, B-frames, flip, rotate, entropy mode,
  H.264 profile and level, HEVC layers, frame skipping, loop filter (H.264).
- **No effect seen:** `video_peak_bitrate` (short clip), HEVC loop filter off, HEVC
  profile 2, `sequence_header_mode`. Not clear whether driver, firmware or test.
- **Not judged:** long-term references and `force_key_frame`, which need a program that
  sets them during the stream; the bit rate of single layers.
- Frames can be handed over compressed: decoded to `Q08C` and encoded from it, 43 and
  45 dB. Decoding to `Q10C` runs; its content was not checked.

## More kinds of decoding (`dec-kinds`)

Identical to software, frame by frame: H.264 baseline, CAVLC, 8 slices, 16 references,
B-pyramid, intra only, constrained intra, intra refresh, open GOP; HEVC slices,
without WPP, 32-pixel blocks with AMP, transform skip, lossless, scaling lists, 8
B-frames, still picture; VP9 16 tiles, error resilient, lossless, alternate references;
AV1 tiles, film grain, screen content, libaom. Also 96x96, 1918x1078, portrait and
**8K in all four codecs**.

- **Interlaced H.264** is refused by the driver ("unsupported content"), no frame.
- **HEVC with 16-pixel blocks: the hardware is right and `ffmpeg` is wrong.** 14 of 30
  frames differed. Against the MD5 sums that x265 puts into the stream, the hardware
  matches in 30 of 30 pictures, `ffmpeg` 8.1.2 in 16; only its colour planes are
  wrong, and only with deblocking and SAO both on. It fits a patch posted in December
  2021, "avcodec/hevcdec: fix the order of in-loop filters"
  (https://patchwork.ffmpeg.org/comment/68949/). Whether that was merged is not known.

The decoder has no picture options: its controls only state profile, level and tier.
`display_delay` can only be 0. Not tested: size changes in mid-stream (passed on
`-34`), damaged streams again, the official conformance streams, HDR metadata.

## The core ID

Still the only thing that keeps hardware video out of the daily tree. No answer or
patch for it was found by a web search; the lists themselves were not read. The
cause is known (`docs/video-iris-firmware-2026-12-24.md`): fuse bit 27 makes HP's
firmware refuse core ID 1 on Linux' command path.

**Other ways, and why not:**

| Way | State |
| --- | --- |
| Core ID 1, as Windows and Qualcomm's driver send | refused by HP's firmware on Linux' path |
| Core ID 2, the second core | accepted, no frame ever; its power domain did not come on (`-15`), and one such trial hung the laptop on `-26`. Not to be repeated |
| Core ID 3 or 5, or none | 3 and 5 contain the refused bit (read in the firmware); without an ID the start is refused |
| **ID 2 during the start, then 4** | **works: both select by a rule of the firmware that skips the wrong check** |
| Windows' command path in the firmware | does not check; another protocol where the host parses the video. A new driver |
| Other firmware | must be signed for HP; a corrected one can only come from HP or Qualcomm |

**The second core** is most likely switched off on this chip: Windows never uses it, and
it does not power up on Linux. Not proven. One core does 4K at 230 frames a second.

**Proposal for `-38`:** turn the two options into a driver rule: on Mahua, and only if
the fuse has bit 27 set and bit 28 clear, send ID 2 while a port starts and 4
otherwise. It stays our own patch: it goes around a check in the firmware.

Encoder, not tested: options changed during the stream, a suspend during an encode, screen recording, browsers, hardware decode
into encode in one pipeline (GStreamer's `h264parse` is not installed), battery
power against software encoding.
