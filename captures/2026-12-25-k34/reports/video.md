# Hardware video (Iris): findings, 2026-12-25

Kernel `-34`, test device tree, `diag_core_id=4`, `diag_start_core_id=2`. All settings are back at
-1 / 0 / N and `fw_level` 0; the core is runtime-suspended. No SMMU fault and no hang of the laptop.
Files are in `scratchpad/video/` (lost at reboot): `v4.py`, `dec.py` (a V4L2 client in Python), `t*.py`, `e1.py`, `gs.py`.
Built here: two small preload libraries, `trace.so` (logs V4L2 calls) and `shim.so` (below), both before the
short "no builds" order; nothing was compiled after it. No kernel code was built.

## 1. Ordinary programs: a race in the iris driver, already fixed on the list

**Observed.** The same ffmpeg command gives all frames right, or 0 to 2 frames, or an abort. With MP4 input,
6 of 16 runs of H.264/HEVC were complete and identical. VP9 passed 9 of 9. The call trace shows two orders:

| Who is first | What the driver sends | ffmpeg |
| --- | --- | --- |
| firmware parses the header, then capture STREAMON | source change only | 30 of 30 frames |
| capture STREAMON, then the header | source change, an empty LAST buffer **and `V4L2_EVENT_EOS`** | "end of file" |

- ffmpeg stops because of the **EOS event** (`v4l2_handle_event()`: `ctx->done = 1`). It checks the LAST flag only
  while draining. The document says it is the empty buffer; that is not the cause.
- **Proof:** `shim.so` holds the first capture STREAMON until the source-change event is there. With it
  **30 of 30 ffmpeg runs (H.264, HEVC, VP9) were complete and identical**. No kernel or ffmpeg change.

**Who is at fault: both.**
- iris: `iris_vb2_buffer_done()` and `iris_vb2_buf_queue()` send EOS for every LAST buffer. `dev-decoder.rst` says EOS
  means the end of the stream and a source change means a new format. Venus sends EOS there too, but it refuses
  `G_FMT` on the capture side until the header is parsed (`vdec_check_src_change()`), which most likely keeps ffmpeg
  out of the race (read, not tested).
- ffmpeg 8.1 and master (`v4l2_try_start()`) start capture right after the first packet, and send
  `V4L2_DEC_CMD_START` on the event without waiting for the LAST buffer.

**Upstream patches that exist:**
- Kernel: Dmitry Baryshkov, "media: iris: fix decoder firmware crashes and stalls", v2, 26 patches, 2026-12-18,
  state "new" (patchwork.linuxtv.org, message-id `20261218-iris-gen1-fixes-v2-*<email>`).
  02 waits with the capture setup until the header is parsed (its text describes exactly this failure, seen on SC7280);
  17 sends no EOS on a size change; 18 and 19 fix size changes with ffmpeg; 11 is the START fix; 20 empty frames.
- ffmpeg: "v4l2_m2m_dec: start capture after source change event is received" (Ming Qian, 2021-07-29, patch 29112),
  never merged. It is what the shim does.

**Programs:**

| Program | Result |
| --- | --- |
| GStreamer 1.28 `v4l2h264dec/h265dec/vp9dec/av1dec` | **works now**: 42 of 42 runs, 8 and 10 bit, 720p and 1080p, all frames identical, in order; size changes pass (60 of 60 frames out, content not compared) |
| ffmpeg `*_v4l2m2m` | race above; hangs at a size change in the middle of a stream even with the shim (6 of 6; upstream patches 18/19 describe this). Has no AV1 V4L2 decoder (patch of 2026-08-07 not merged) |
| mpv (not installed) | uses ffmpeg's wrapper as `--hwdec=v4l2m2m-copy`; not in its automatic list. Same race (from source) |
| Firefox 161 (snap) | its V4L2 path asks ffmpeg for `DRM_PRIME` frames; stock ffmpeg's wrapper has none, whether the snap's own libavcodec 60 is patched for it is not known. Most likely does not work (from source, not run) |
| Chromium (not installed) | `use_v4l2_codec = false` by default on Linux; needs its own build (from source) |

For GStreamer players the parsers are missing: `h264parse`, `h265parse`, `vp9parse`, `av1parse` are not installed.
I fed the decoder from Python instead. `gstreamer1.0-plugins-bad` (1.28.6 in the archive) should bring them (not checked).
**This is the shortest way to a working player:** that package plus the kernel change in section 4.

**Next:** backport the series and test ffmpeg without the shim. The shim is an `ioctl` wrapper: at the first capture
`VIDIOC_STREAMON` on a file descriptor it calls `poll(fd, POLLPRI, 500 ms)`, then the real ioctl.

## 2. More decode evidence

All with frame-by-frame comparison against software.

| Test | Result |
| --- | --- |
| **8K**: 7680x4320 H.264, HEVC, VP9, AV1; 8192x4320 HEVC | all identical |
| 4096x2304, 4096x2176, 4096x4096, 2160x3840 (portrait), 96x96 | all identical |
| Size change in the stream (1280, 640, 1920, 1280 and 640, 1280, 640), 4 codecs | 560 of 560 frames identical |
| Seek (OUTPUT off/on) to a key frame and into the middle, 4 codecs | no wrong frame shown; decoding resumes at the next key frame |
| Damaged input (bit flips, missing and cut packets, start without a key frame), 4 codecs | no firmware error, hang or fault; a clean clip after each codec's set was perfect |
| `Q08C` / `Q10C` output, 720p to 2160p | right number and size of frames, no error. **Content not verified**: needs a UBWC reader (GPU import) |

Damaged frames are only partly flagged: after three missing H.264 packets, 17 frames came, 6 right, none marked bad.

Speed (free running, CPU time of the whole program; other work was running):

| Clip | Hardware | CPU per frame | Software, 1 / 3 threads | CPU per frame |
| --- | --- | --- | --- | --- |
| 1080p H.264 8 bit | 750 fps | 0.12 ms | 671 / 1324 fps | 1.5 ms |
| 2160p HEVC 10 bit | 165 fps | 0.9 ms | 32 / 74 fps | 32 ms |
| 2160p AV1 10 bit | 145 fps | 1.0 ms | 65 / 97 fps | 16 to 20 ms |
| 8K HEVC 8 bit | 55 fps | 2.1 ms | not measured | |

Battery power was not measured. Next: play 4K at real speed for some minutes each way and compare the battery's power reading.

**Two driver bugs seen:**
- **Visible size lost.** `S_FMT` on the capture side, even with the same values, resets the crop to the coded size:
  1920x1080 H.264 becomes 1920x1088, 640x360 HEVC becomes 640x368 (`iris_vdec_s_fmt()`, capture case). The rule is
  that the default is the visible size. Programs that call it get garbage lines at the bottom. I found no patch for it.
- **START after a size change kills HEVC.** `V4L2_DEC_CMD_START` instead of new buffers: H.264 fine 5 of 5, HEVC session error
  `0x4000003` 5 of 5. Likely because the driver does not queue its internal picture buffers again. Upstream patch 11
  fixes that for Gen1 firmware; whether it covers this case is not known.

## 3. The encoder

**Observed:**
- Earlier the raw port was started first and the coded port failed. I swapped them: now the coded port starts and the
  **raw** port fails (`venc_c2Start(3951): ... error response for port 0`). So the failure belongs to **the second port
  to start**, when the real session is set up, not to "port 1".
- The kernel log of the morning's runs shows Worker, VPPSG, VSPAP (the last two twice) and Reorder being created, no error text,
  then the refusal. `session error 0x1000005` is just the START command echoed with an error flag, not a new error code.

**Static clues in `qcvss8480.mbn`:**
- `VenusVencFWSanityCheck`, `VenusVencFWSesson_VPP_BSE_Init` and `VenusVencFWSessonInit` stand together in the function names.
  VPP and BSE are the hardware blocks.
- The encoder has another fuse check: `%d X %d @ %d with %d Pipe and fuseMonitorVal %x is not supported`. It has **not**
  appeared in the log.

**Inferred, not shown:** the start sets up VPP/BSE on the core index held at that moment (1, no power), finds it dead and gives up.
The decoder touches the core only per frame. If so, **no order of host commands helps**: the start accepts only index 1.

**Upstream:** I found no encoder patch for Glymur/Mahua. Mahua v5 (Deepa Guthyappa Madivalara, 2026-12-16) always picks core 0 and sets no
fuse exception, so it fails here. The `-8` crop lines have a patch: Loic Poulain, "venc: keep the crop rectangle in visible
resolution space", v2, 2026-11-17 (under review).

**Next (Windows side, Ghidra):** start at the string `VenusVencFWSesson_VPP_BSE_Init` and look for a read of the core power status or of
session `+0x564/+0x568`. Better: ask Qualcomm on the Mahua thread whether fuse bit 27 is expected and which core ID to use.

After my one failed encode the usual `0x5000003` came once, this time also with `failed to suspend`; all later sessions were right.
`check-video.sh` treats that line as "reboot first"; here it was not needed.

## 4. Proposed kernel change (not built)

1. **Backport** the whole 26-patch series (02 needs 01) plus Loic Poulain's encoder crop patches. Patches 05, 08 and 13 (lost
   sessions, silent firmware, commands after an error) may also help with the crash after a failed encode.
2. **Replace the debug options** by a quirk, on only where it is needed:
   - in `iris_core_init()`, after the firmware boots: `core0_fused = pdata->check_core0_fuse && (readl(WRAPPER_EFUSE_MONITOR) & BIT(27))`;
   - `iris_set_core_id()`: send 4 instead of 1 when `core0_fused`;
   - `iris_hfi_gen2_session_start()`, decoder: send ID 2, `HFI_CMD_START`, ID 4 when `core0_fused`.

   `check_core0_fuse` goes into the Mahua platform data. Send nothing between START and the second ID, and no buffer before it.
   The three commands should be written under one hold of the core lock.
3. **Hide the encoder** when the quirk applies. The nodes are registered before the fuse can be read, so either register
   the encoder after the first firmware boot, or refuse its open with `-ENODEV`. Refusing also stops the crash of the next session.
4. **Keep the visible size** in `iris_vdec_s_fmt()`: on the capture side do not touch `inst->crop` once the header is parsed.
   This one can go upstream alone.
5. **Daily device tree:** enable the video node only with 2 and 3 in place. Keep WirePlumber's V4L2 monitor off.

The ID trick depends on this firmware build (`video-firmware.3.6-aeb98f00`). A firmware update could end it, so it is a local patch,
not one for the list. The report to Qualcomm is.

## 5. Corrections to `docs/video-late-core-2026-12-25.md`

- "`ffmpeg` most likely takes [the empty buffer] for the end": it is the EOS event (section 1).
- "It returned one frame": the test fed a raw `.h264` file, which has no time stamps. The ffmpeg program then drops frames with equal times,
  even when all are decoded (`30 frames decoded ... drop=29`). Test ffmpeg with MP4 or with `-fps_mode passthrough`.
- "The start of the compressed port (1)" fails: it is the second port, whichever it is.
- "Not tested: compressed formats, sizes above 4K, damaged streams, real programs": now tested as above.

## Still unknown

Hours of playback, suspend with an open session, interlaced video (the driver refuses it by design), `Q08C` picture content, power use,
Firefox in practice, whether other Mahua laptops have fuse bit 27 set.
