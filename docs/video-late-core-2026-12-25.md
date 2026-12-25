# Video: Hardware Decoding Works on Linux, December 25, 2026

**Second run (`video-test-20261225T062220.txt`): H.264, HEVC and VP9 decode in
hardware, each with 60 of 60 frames identical to the software decode.** Kernel
`7.4.0-glymur-34`, test device tree, `check-video.sh --late-core`, 1280x720
8-bit clips of 2 s. Core ID 4, and 2 only while a port starts. No SMMU fault
and no hang. This also confirms the reading of the firmware in
`docs/video-iris-firmware-2026-12-24.md`: only the property and the start check
the core, and ID 4 selects the one Windows uses.

## Corrections, later the same day

From `captures/2026-12-25-k34/reports/video.md`:

- `ffmpeg` does not stop at the empty buffer but at the `V4L2_EVENT_EOS` that
  iris sends with it, and only when capture starts before the header is parsed:
  a race. H.264 and HEVC were right in 6 of 16 runs, VP9 in 9 of 9. With the
  capture start held back, 30 of 30. A posted iris series fixes the driver side.
- GStreamer's V4L2 decoders work: 42 of 42 runs, all four codecs.
- Sizes up to 8K, size changes in mid-stream, seeking and damaged input: no
  fault or hang. 4K HEVC 10-bit: 165 frames a second.
- The encoder fails at whichever port starts second, not at "port 1".

## Every format (`check-video-formats.py`)

| Decode | 720p | 1080p | 2160p |
| --- | --- | --- | --- |
| H.264 8-bit | pass | pass | pass |
| HEVC 8-bit, 10-bit | pass | pass | pass |
| VP9 8-bit, 10-bit | pass | pass | pass |
| AV1 8-bit, 10-bit | pass | pass | pass |

Also H.264 at 1366x768 and 320x240. Each is 30 of 30 frames identical to
software. A 1080p clip of 600 frames took about 1 s; two decodes at once work
(three rounds each). No SMMU fault.

Not tested: the compressed output formats (`Q08C`, `Q10C`), sizes above 4K,
interlaced or damaged streams, hours of playback, suspend, real programs.

## The encoder

H.264 and HEVC fail in every try: five sizes, B-frames, GOP, rate control,
level, profile, one or two pipes.

- The start of the raw port (0) succeeds with ID 2 and is refused with ID 4
  (`venc_c2Start(3797): Configured core 0 is not supported`). So the way around
  the check works for the encoder too.
- The start of the compressed port (1) passes the check. The firmware logs
  `LOAD_RESOURCES`, creates the Worker, VPPSG, VSPAP and Reorder components and
  then answers with an error (`venc_c2Start(3951)`) and no reason.
- **Guess, not shown:** at this point the session holds ID 2, the core without
  power, and the encoder may set up something on that core, while the decoder
  reads the core only for each frame.
- **Read in the firmware the same day:** most likely not the core but a buffer
  that is too small (`docs/video-encoder-arp-2026-12-25.md`).
- **A failed encode breaks the next session:** the firmware reports system
  error `0x5000003` in the first session after it, also after 3 s or more of
  idle time, and restarts. The session after that works. Seen every time after
  a failed encode with the late core ID, and in one of three tries after a
  session the firmware had refused. Until the encoder works, it should not be
  offered to programs.
- Seen on the side: at 1080p the raw port's crop is sent as -8 lines
  (`right:65535 bottom:65528`). `iris_hfi_gen2_set_crop_offsets()` takes the
  difference of raw height and crop height without a check. Not the cause: 720p
  fails too. To be checked against the current source.

## What is missing for daily use

- The core ID switch is a debug option of the test kernel, off by default, and
  the daily device tree has no video core. Both need a kernel change.
- `ffmpeg`'s V4L2 decoder stops at the format change (below), so programs that
  use it will not work until that is solved in the driver or in `ffmpeg`.
- The encoder, or a way to leave it out.

## First run

First run of the way around the disabled-core check
(`docs/video-iris-firmware-2026-12-24.md`), on `7.4.0-glymur-34` with the test
device tree (`video-test-20261225T061907.txt`). The test said "no trial decoded
the clip" and "the video core hung". Both lines mislead.

## Observed

| Trial | Core ID / at start | Result |
| --- | --- | --- |
| 1 | 4 / 2 | both ports start, no error; the firmware parses the first frame and reports the format; the session is closed about 4 ms after the start |
| 2 | 4 / 2, partial buffer for AV1 only | the same |
| 3 | 4 / 4 | `Configured core 0 is not supported`, then session errors |

- Trials 1 and 2 are the first sessions that name core 0 and are not refused.
- Trial 3 confirms the reading of the firmware: ID 4 selects core 0, and the
  start checks it again.
- No hang: `ffmpeg` aborted on an assertion in trial 3 (exit 134), which the
  script counted as one. The firmware kept answering, and the kernel logged no
  failed suspend and no SMMU fault.

## Why no frame came

The firmware ends the format change with an empty buffer flagged
`HFI_BUF_FW_FLAG_PSC_LAST`. The driver passes it on as `V4L2_BUF_FLAG_LAST`
and sends `V4L2_EVENT_EOS` with it. `ffmpeg` takes the event, not the buffer,
for the end of the video (corrected, see the top): it returned one frame,
exited with 0 and closed the session. So no frame reached the decoding hardware. The
second run, without `ffmpeg`, got past this point with the same settings.

## Changed

`check-video.sh --late-core` now decodes with `v4l2-ctl`, which goes on after a
format change, and compares the NV12 frames with a software decode
(`video-frames.py`). Only a timeout counts as a hang. Trial 3 is gone. The
encode still goes through `ffmpeg`.
