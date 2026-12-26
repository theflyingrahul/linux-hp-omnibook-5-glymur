# The Video Encoder Works, December 26, 2026

`7.4.0-glymur-36`, test device tree, core ID 4 and 2 while a port starts,
`diag_enc_arp_size` set. **H.264 and HEVC encode in hardware up to 4K.** No hang
and no SMMU fault. All settings are back at their defaults.

## The buffer size

| ARP buffer | Result |
| --- | --- |
| 204,800 (the driver's), 262,144, 311,296, 344,064, 352,256, 356,352 | start refused, no data |
| **360,448**, 401,408, 405,504, 409,600 | works |

360,448 is what Qualcomm's downstream driver uses for two cores of this
generation, so the first form in `docs/video-encoder-arp-2026-12-25.md` is the
right one and the estimate of 409,600 was too high. Nothing but this size
differs between the rows, so it is the cause.

After a refused start the firmware reports system error `0x5000003`, and often
the next session fails too. The one after that worked every time.

## Formats

`check-video-formats.py enc`, 30 frames each, compared with the source:

| Test | PSNR (dB) |
| --- | --- |
| H.264 720p, 1080p, 2160p | 49.5, 46.7, 41.5 |
| HEVC 720p, 1080p, 2160p | 53.4, 53.5, 42.5 |
| H.264 and HEVC 1366x768 | 49.3, 53.1 |
| H.264 and HEVC 720p, constant 4 Mbit/s | 44.5, 44.7 |
| H.264 720p with B-frames; baseline | 47.4; 49.8 |
| H.264 320x240 | 50.3 (by hand, see below) |

30 frames of 4K took 0.19 s including the start. 20 encodes in a row, H.264 and
HEVC in turn, gave the same bytes each time. A 4K H.264 and a 1080p HEVC encode
ran at once, and so did a 4K encode and an H.264 decode.

The script fails 320x240. This is the driver's default size, for which it
reports the visible picture; `v4l2-ctl` then expects frames without padding. For
other sizes it reports the padded size as the crop. Loic Poulain's posted "keep
the crop rectangle in visible resolution space" is about this.

## Programs

- **GStreamer** (`v4l2h264enc`): works, 720p, 49.8 dB. `v4l2h265enc` not tried.
- **`ffmpeg`** (`h264_v4l2m2m`, `hevc_v4l2m2m`): works, 45 dB at 4 Mbit/s, if the
  height is a multiple of 32. Otherwise it crashed, 6 of 6 at 720p.
  - Cause: `v4l2_buffer_swframe_to_buf()` in `libavcodec/v4l2_buffers.c` copies
    as many lines as the driver's padded format has. For 720p that is 736. The
    crash dump shows a copy of 942,080 bytes out of a picture of 921,600.
  - A bug of `ffmpeg`, also in its master branch; not reported yet. When it does
    not crash, the picture gets lines that are not its own.
  - Until then: `-vf pad=1280:736` (1088 for 1080p). The added lines stay in the
    video.
  - It writes the stream header as a first packet with time 0, hence the
    "Non-monotonic DTS" warning.

## Next

1. The size as a driver change: in `-37`, for the one-core variant only
   (`upstream/qcom-next/0018`).
2. The core ID stays a debug option until Qualcomm answers on the Mahua thread
   (`docs/kernel-37-review-2026-12-26.md`).
3. Report the size on the Mahua thread, and the `ffmpeg` bug.

Not tested: suspend during an encode, long recordings, 10-bit (the driver offers
only 8-bit input), the compressed input format, screen recording and browsers.
