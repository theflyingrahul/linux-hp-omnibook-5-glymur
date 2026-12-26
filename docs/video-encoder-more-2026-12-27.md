# Video: Speed, Every Encoder Option, More Kinds of Decoding, December 27, 2026

Kernel `-37`, test tree, `diag_core_id=4 diag_start_core_id=2`, no buffer option. After
`docs/video-encoder-works-2026-12-26.md`. **No fault, no lost frame in the tests of this first part; a
fault was found later, below.**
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

## A fault: a stop during an unfinished drain locks up the firmware

At the end of a video a program may ask the encoder to finish what it has (drain,
`V4L2_ENC_CMD_STOP`) and then stop the streams. **If the stop comes before the drain
is finished, HP's firmware never answers it.** Every later video session then hangs
until `qcom_iris` is reloaded; the rest of the laptop is not affected.

Found with `ffmpeg`: at real-time speed 6 of 8 (H.264), 4 of 8 (HEVC), 7 of 8
(1280x736); flat out 0 of 8; with 16 or 32 output buffers 0 of 30. GStreamer waits for
the end: 0 of 58. Then taken apart with `iris-stop-test.c`, 4 runs each:

| End of the encode, 4 output buffers, H.264 | Locked up |
| --- | --- |
| drain, stop at once, buffers handed back as usual | **4 of 4** |
| buffers held back, drain, stop after 0, 30 or 1000 ms | **12 of 12** |
| the same, output side stopped first; the same in HEVC | **8 of 8** |
| buffers held back, drain, 1 or all given back, stop at once | **8 of 8** |
| buffers held back, drain, all given back, 30 ms, stop | 0 of 4 |
| buffers held back, **no drain**, stop, either side first | 0 of 8 |
| 32 buffers, held back, drain, 30 ms, stop | 0 of 4 |
| drain only after every packet is out and with a free buffer, stop at once, H.264 and HEVC | 0 of 8 |
| drain after every packet is out, but no free buffer, stop | **4 of 4** |
| drain after all input is back, packets still waiting, stop | **4 of 4** |

So the order of the stops, the codec and the waiting time do not matter, and missing
buffers matter only because the drain cannot finish without them. After it the
firmware reports itself idle but refuses to power down ("skip power collapse", every
1.5 s). The programs do nothing forbidden: V4L2 allows a stop at any time.

**Way around it now:** `ffmpeg -num_capture_buffers 32`. It only makes it unlikely.

**For the driver** (`-38`), drafted in `patches/kernel/drafts/`:

1. **Recover, `0007`.** After the timeout the driver only marked the session as failed;
   its full restart (`iris_sys_error_handler`) ran only when the firmware reported an
   error itself. Now a stop without an answer starts it too. It covers every case, but
   costs the 1 s timeout and ends the other video sessions as well.
2. **Avoid, `0008`, Mahua only.** The driver keeps the drain until all input is back,
   an output buffer is free and nothing has moved for 50 ms, then sends it. A stop
   before that simply drops it. The end of each encode comes 50 ms later. It does not
   count packets, because with B-frames or frame skipping fewer come out before the
   drain than pictures went in; for B-frames a small window stays, which `0007` covers.

Both apply after `0006` on the `-37` series and passed a syntax check against the
7.0 headers. **Not built, not run.** To test on `-38`:

- `iris-stop-test /dev/video1 4 0 1 o 0` and `4 1 1 o 30`: quick stops, exit 0, and
  the next encode works. Also with `HEVC=1` and order `c`.
- With B-frames (`v4l2-ctl` or GStreamer, `video_b_frames=1`), stopped during the drain:
  at worst 1 s, then "restarting it" in the kernel log, and the next encode works.
- `ffmpeg` at real-time speed, 10 times, without `-num_capture_buffers`.
- `check-video-formats.py` and `check-video-options.py` as on `-37`: the same results,
  no frame missing at the end.

Not known: whether other Iris chips do it, or whether the core ID trick plays a part
(without it nothing encodes here); whether the decoder has the same fault.

## Settings changed during a stream

With GStreamer, both codecs, 150 frames: the bit rate (8 to 1 and back to 8 Mbit/s:
about 0.8 and 8.3 measured) and the key frame distance follow at once.
`force_key_frame` works each time when set as a control; of GStreamer's own key frame
events only the first had an effect. A distance of 10 gives a key frame every 11
pictures: the driver counts the pictures between them. Long-term references are
accepted and the stream decodes; whether they are used was not checked. The six
controls the sweep had missed give valid video too, and the bit rate of layer 0 works
without layers, as the total.

## Official test videos

From FFmpeg's test suite, compared with `ffmpeg` frame by frame:

| Set | Identical | Not offered by the driver or not judged | Open |
| --- | --- | --- | --- |
| HEVC, 173 | 155 | 6 other colour formats, 1 more 4:4:4, 2 below 96 pixels, 2 above 8192, 1 cropped with an offset | 6, see below |
| H.264, 116 | 63 | interlaced, extended profiles, FMO, 1 cropped with an offset, 3 other | |
| VP9, 226 | 149 | 65 below 96 pixels, 10 other formats | 2: `resize`, `intra-only` |
| AV1, 10 | 6 | 2 change size, 2 have spatial layers | |

- **`NUT_A` (two versions) and `RPS_D` (two): the hardware is right.** All 34 and 68
  pictures match the MD5 sums in the stream (one version of each checked); `ffmpeg`
  puts out only 32 and 33.
- **Open:** `RAP_B_Bossen_1` gives no picture at all, and `DELTAQP_A_BRCM_4` one of 39
  too few. Size changes were not judged: `v4l2-ctl` does not follow them (they passed
  on `-34`).
- The files the driver does not support end with an error message and no harm.

## Programs and power

- **Firefox decodes in software.** The snap package finds no GPU ("no DRM device"), so
  it never tries the video core. Not a driver fault.
- **Power:** 1920x1088 at 30 frames a second, 8 Mbit/s, on battery, brightness 289 of
  2047, laptop untouched, 70 s each, last reading:

| | Battery | CPU, of one core |
| --- | --- | --- |
| nothing, before and after | 3.9 and 3.7 W | |
| **hardware H.264** | **3.6 W** | 2 to 3 % |
| software x264 `veryfast` | 6.9 W | 80 to 87 % |
| **hardware HEVC** | **3.9 W** | 3 % |
| software x265 `ultrafast` | 8.8 W | 176 % |

  Hardware encoding is lost in the noise of the idle laptop; software costs 3 to 5 W.
  One run each. Shorter runs are worthless: the reading changes only every 10 s and
  still falls 30 s after a job.

## Sleep during video

Three practice sleeps (`check-dsp-stall.sh 3`) while GStreamer encoded live and a VP9
clip was decoded again and again: none refused, 1800 frames written without a decoding
error, every decode identical, no fault afterwards. Not a real sleep.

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

**The rule is drafted:** `patches/kernel/drafts/0006`, checked against the `-37` series
and with `checkpatch`, **not built and not run**. A syntax check found a missing include in
its first version; fixed.

Not tested: a real sleep during an encode, HDR metadata, screen recording, hardware decode
into encode in one pipeline (GStreamer's `h264parse` is not installed).
