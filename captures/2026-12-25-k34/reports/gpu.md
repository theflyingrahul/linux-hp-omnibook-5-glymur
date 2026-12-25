# GPU, display and GPU compute (2026-12-25, kernel 7.4.0-glymur-34, test DT, battery)

Method: sysfs, debugfs, journals of 15 boots, tracepoints, KMS and EGL queries, short `glmark2`/`vkcube` runs
(under 25 s). `-34` driver source read at qcom-next `8f886faff6c7`; compared with mainline master, 2026-12-25.
Nothing was changed, no setting written. **Nothing was compiled**; only Python scripts and installed tools.
The desktop was never truly idle: a terminal was redrawing at about 15 frames/s in all "light use" numbers.

## Ranked summary

| # | Finding | Next step |
| --- | --- | --- |
| 1 | Our Mesa has a known bug that shows NV12 video buffers with wrong colours in some programs; fixed in 26.3.3 | build Mesa 26.3.3 (Windows side) |
| 2 | OpenCL is absent; Vulkan compute is there | build Mesa with rusticl in the same step |
| 3 | A GPU hang leaves no crash dump on `-34` | take the 7.5 patches |
| 4 | Display planes always convert video with BT.601; HD video shown directly would have wrong colours | posted patch |
| 5 | No free "overlay" plane, and GNOME does not use overlays: windowed video is always composited | none short term; full-screen first |
| 6 | The `wlan` power counter follows GPU load, not Wi-Fi traffic | correct the doc |
| 7 | GPU stays powered 66 ms after every tiny job; no power collapse between frames | ask upstream |
| 8 | Panel: 60 Hz, 8-bit, SDR, no PSR. No kernel work can add these | close these items |

## 1. GPU state

- **Top speed is reached and real.** `glmark2` terrain off-screen: devfreq 1.70 GHz, clock measured from the
  submit tracepoints 1711 MHz (mean, weighted by time), 51 °C, `igpu` 9.4 W. Light use at the 760 MHz step
  measures about 757 MHz. So drm/msm issue #109 (X2-45 runs at half clock from 760 MHz up with ACD on) is
  **not** seen here at 760 or 1700. Steps 820 to 1550 were not measured.
- **Speed bins and OPPs match upstream.** Fuse 357 is bin 2: `opp-supported-hw` allows 1.70 GHz, not 1.85. The
  live DT already has Mahua's own table (split 915 to 1350 entries, Akhil Oommen, posted 2026-12-14).
- **Devfreq** only uses 310, 760 and 1700 MHz in practice (`trans_stat`: 10,677 jumps 310 to 760, none to 820
  through 1350). Cause, from the source: after more than 50 ms idle, msm asks for twice the current clock
  (620, rounded up to 760) for one 50 ms poll. Harmless; jobs then take 0.18 ms (GNOME Shell) and 0.35 ms (ptyxis).
- **Power collapse works, but late.** Runtime PM suspends the GPU (`gx_gdsc` off seen), 5 to 6 times a second in light
  use. `autosuspend_delay_ms` is 66, so with 15 small jobs a second the GPU was powered 61 % of the time since
  boot while busy about 0.8 % of it. Inter-frame power collapse (IFPC) would fix that. The Mahua and X2-90 entries
  carry an IFPC register list but not the `ADRENO_QUIRK_IFPC` flag, in `-34` and in mainline; X1-85, A830 and
  A840-class have it. Reason not stated anywhere I found. Possible gain is small: `igpu` reads only 0.1 to 0.25 W.
- **GMU:** firmware v5.2.38, no HFI error or timeout. **Faults:** none in 15 boots (`-29` to `-34`): no hangcheck,
  recovery, GPU SMMU fault or devcoredump. The one known lockup is still the `-17` one.
- **No crash dump support on `-34`:** `a8xx_gpu_funcs` has no `gpu_state_get`, and debugfs `gpu` returns "No such
  device". A hang would log a line and nothing useful. Mainline has it: `b5048f371c` (devcoredump for a8xx),
  `ee76c7bb34` (hang check that understands preemption), `d7282cdff1`/`cb5132e0d3` (correct error messages; `-34`
  overwrites the status while decoding it). All in the 7.5 merge.
- **"Zap shader not enabled - using SECVID_TRUST_CNTL":** normal. The GPU starts in secure mode. Boards with a
  signed "zap" firmware leave it through TrustZone; without a zap node in the DT, the driver writes the register
  itself. If the firmware forbade that, the GPU would fault at once. It does not. No action.
- Mainline's X2-90 entry has `clx_tbl` and `limits_tbl` (current limiting); the Mahua entry has neither, there as here.
  Effect unknown. Worth asking Akhil Oommen.

**Doc correction, `docs/gmu-sync-state-2026-11-06.md`:** its open point is solved in `-34`. The log shows
`bound 3d6c000.gmu (ops a6xx_gmu_bind_ops)`, there is no `sync_state() pending` line, and the three multiport USB
domains are `off-0`, even with `pd_ignore_unused` on the command line. The fix is in mainline as `0d5461dd40`.

## 2. Mesa, Vulkan, OpenCL

- **In use everywhere:** our `/opt/mesa-glymur`, 26.3.0-devel `cec59b29` (2026-09-30). OpenGL 4.6, GLES 3.2, Vulkan
  1.4.363 (turnip). Ubuntu here is **26.10** with Mesa 26.2.4. The docs still say 26.04 and 26.0.8. The 26.2 branch
  does not know chip `0x44060030`, so our build is still needed. The 26.3 branch does: **once Ubuntu ships 26.3,
  the private Mesa can go.**
- **Mesa 26.3.3 (2026-12-21) is worth taking.** It is a stable release instead of a snapshot. Fixes that matter here:
    - `9106f58e` YUV dma-bufs reported as external-only. Our build answers `NV12: any` (checked with
      `eglQueryDmaBufModifiersEXT`), which is the bug: some EGL programs then show raw Y/U/V as R/G/B.
    - turnip crash in `tu_AllocateDescriptorSets` from GTK 4 (ptyxis/vte is named in the release notes, 26.3.2).
    - gen8: QCTDD10982019 private memory size, autotune fence, several shader compiler fixes.
    - On main only, not confirmed for 26.3: native P010 sampling (!46656), SVM for OpenCL (!47494).
- **Mesa issue #16482** (T14s Gen 7, X2-85, lost draws) reports chip `44070031`: a kernel without the Mahua entry.
  That is our solved GMEM problem, not a new one. The reporter could be told.
- **Vulkan missing against a full driver:** cooperative matrix, mesh shaders (open MR !47485, a8xx), ray tracing pipeline
  (ray query is there), device-generated commands, shader objects, descriptor heap, video, 64-bit floats. Integer dot
  product exists but no variant is marked accelerated. 16-bit float and 8-bit int work. One compute+graphics queue.
- **Vulkan compute:** the queue and features are present. I did not run a compute shader (no shader compiler installed).
  No cooperative matrix means GPU inference (llama.cpp Vulkan) uses its slower path; it would still be a fair test
  against the NPU.
- **OpenCL: none.** Only the empty loader is installed (`/etc/OpenCL/vendors` missing). Our build has no rusticl. Ubuntu's
  `mesa-opencl-icd` 26.2.4 should reject the chip (inferred from its device table). Freedreno is on by default in
  rusticl upstream. Build needs: `-Dgallium-rusticl=true`, Rust, bindgen, libclc, SPIRV-LLVM-Translator.
- **Small leftover:** `vulkaninfo` lists the X2-85 twice. Ubuntu's `freedreno_icd.json` names the library without a
  path and so also loads ours. `/etc/vulkan/icd.d/freedreno_glymur_icd...json` is now redundant; the installer can
  skip it when Ubuntu's file resolves to `/opt`.
- **Bench:** glmark2 terrain 800x600 off-screen 1261 fps. `vkcube` starts on the X2-85. `kmscube` not run
  (it needs the display).

## 3. Video to screen without a copy

| Format | GPU import (our Mesa) | Display planes (`IN_FORMATS`, all 10 alike) |
| --- | --- | --- |
| NV12 linear | yes | yes |
| NV12 compressed (= QC08C, modifier `0x500000000000001`) | yes | yes |
| P010 linear | yes | yes |
| P010 compressed | **no** | yes, but see below |
| 10-bit QC10C (= P030/TP10 compressed) | **no** (P030 linear only) | only after 7.5 |

- 8-bit video can go decoder to GPU, or decoder to screen, in either form. 10-bit works only through linear P010.
- `-34` decodes compressed P010 buffers as if they were the packed 10-bit layout. Mainline `b8b3062283` separates the
  two and adds P030. So do not use compressed 10-bit scanout before that.
- **Colour bug in waiting:** `dpu_plane.c` uses the BT.601 limited-range matrix for every YUV buffer and offers no
  `COLOR_ENCODING`/`COLOR_RANGE` property. HD video is BT.709. Ramón Jesús Miranda posted the properties on
  2026-12-08; not in mainline. Not visible today because GNOME converts on the GPU. It can appear with direct scanout.
- **Planes:** 10 planes for 8 CRTCs, so 8 are "primary", 2 "cursor", **0 "overlay"**. The driver makes one CRTC per encoder;
  the multi-stream DisplayPort patches raised that to 8. Compositors that look for overlays find none. GNOME 51 does
  not use overlays anyway (mutter !5204 and !2660 are open drafts); it can only scan out a full-screen window.
- GStreamer's `v4l2h264dec` offers dma-buf output as NV12 and P010, linear only. Not run here; decoding is another
  session's subject and still needs a debug option.

## 4. Display

- **Panel (EDID, DisplayID, DPCD capture of 2026-09-29):** Samsung ATNA60KJ02, OLED, 1920x1200, both listed modes
  are 60 Hz, 8 bits per colour, 300 nits. HDR block lists **SDR only**. No refresh range. PSR version 0; HP's manual also
  says "without PSR". So higher refresh, VRR, HDR and PSR are limits of the panel, not gaps in Linux.
- **Link:** 2 lanes, 2.7 Gb/s, 24 bpp. Correct since `-33`.
- **10-bit:** GNOME scans out 10-bit (`XR30`, compressed) to the 8-bit panel. The driver dithers only for 6-bit panels, so
  the two extra bits are cut off. Possible faint banding in gradients; not checked by eye.
- **Backlight:** DP AUX, 0 to 2047, `scale` "unknown". It stood at 2047 (maximum) on battery.
- **Colour:** CTM and a 1024-entry gamma table per CRTC; GNOME uses the gamma table. No plane colour pipeline: the client
  capability is refused. The connector has no `Colorspace`, `HDR_OUTPUT_METADATA`, `max bpc` or `vrr_capable`; that
  concerns external monitors only. No msm series for HDR metadata or VRR found.
- **Known open upstream bug, two displays:** drm/msm #102 and #89. A colour change (night light, profile) re-allocates
  hardware blocks without a full mode set; result can be a half-black or frozen display after wake. Not seen here.
- **Writeback:** connector present (NV12 and RGB, up to 4096 wide). Nothing uses it. The Glymur table defines
  `glymur_cwb` and then uses `sm8650_cwb`; same addresses, only the length differs, so harmless. Also in mainline.
- **Journal:** this boot only `PUSH_IDLE pattern timedout`, at the moment the external monitor was unplugged. Older errors
  (`-31`, `-33`: link training, `rc=-107`, frame timeouts) are all external-monitor cases already documented.

## 5. What compositing costs

- Three windows in light use: 15 commits/s, GNOME Shell and ptyxis each about 15 GPU jobs/s, together 0.8 % busy.
  Every redraw comes from a program; no evidence of GNOME waking by itself, but no true idle could be measured.
- Power, 9 s windows, GPU load off/on/off/on:

| | `sys` | `soc` | `igpu` | `dram` | `wlan` | Wi-Fi traffic |
| --- | --- | --- | --- | --- | --- | --- |
| off | 7.1 / 6.9 W | 2.2 / 2.0 | 0.18 / 0.08 | 0.30 / 0.29 | 2.85 / 2.27 | 0.08 / 0.01 MB |
| on | 24.8 / 23.9 W | 13.2 / 12.7 | 9.1 / 8.7 | 1.42 / 1.39 | **4.31 / 4.60** | 0.01 / 0.01 MB |

- **Doc correction, `docs/not-wired-up-2026-12-25.md`:** `wlan` rises by about 2 W with GPU load and no Wi-Fi traffic, twice. It is
  not a clean Wi-Fi reading; more likely another or a shared rail. "Wi-Fi uses more than the whole SoC" should go.
- About 5 W of the 7 W lies outside the SoC counter. With an OLED at full brightness the panel is probably a large part
  (inferred, not measured). Compositing itself is a few tenths of a watt: brightness and dark content matter more.
- Without PSR the display reads the frame from memory 60 times a second always (vote: 874 MB/s). Upstream msm has no
  system-cache support for the display that would avoid it.

## Next steps by value

1. Windows side: build Mesa **26.3.3** with rusticl. Then check `NV12` shows `external`, `clinfo`, `check-mesa.sh`.
2. Next kernel: move to a 7.5 base, or backport `b5048f371c`, `ee76c7bb34`, `d7282cdff1` (they need their series) and `b8b3062283`.
3. Owner, no build: compare battery power at 100 % and 50 % brightness, bright and dark window, 2 minutes each.
4. When hardware decode leaves debug state: full-screen NV12 playback, and take the `COLOR_ENCODING` patch first.
5. After step 1: llama.cpp on Vulkan and OpenCL against the NPU numbers.
6. Ask upstream (Akhil Oommen, Rob Clark): is IFPC safe on X2-85, and does Mahua need the CLX and limits tables?
7. Docs: the two corrections above, the Ubuntu and Mesa versions, and close PSR/VRR/HDR as "panel cannot".
