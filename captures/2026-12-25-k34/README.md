# Kernel -34, December 25, 2026: logs for the Windows side

`7.4.0-glymur-34`, on battery, **test device tree** in the three boots up to
06:13; `suspend/` is from the daily tree. Serial
numbers, addresses, UUIDs, the machine ID and the user name are replaced;
`audit` lines are left out of `kernel-boot-0613.txt`.

**From 06:39:51 on, an interrupt storm took nearly all of CPU 0.** CPU speed
and battery numbers after that are not valid.

| File | What it shows |
| --- | --- |
| `kernel-boot-0607.txt`, `boot-...ad218f2c.txt` | first boot, install only |
| `kernel-boot-0610-frozen.txt`, `journal-boot-0610-frozen-end.txt`, `hwkey-...` | the freeze in the wrapped-key test |
| `kernel-boot-0613.txt`, `boot-...fb9f0262.txt` | the long boot: video, NPU, the storm |
| `interrupts-dp-storm.txt`, `dp-storm-debugfs.txt`, `dp-storm-trace.txt` | the storm while running: counts 5 s apart, DisplayPort state, power domains, clocks, function trace of the handler |
| `video/` | first run (ffmpeg stops) and second run (H.264, HEVC, VP9 right; encoder fails) |
| `npu/` | five runs in order, FastRPC journal with DSP messages, operation checks, perplexity, precision modes |
| `suspend/` | the suspend tests of the 07:08 boot on the **daily** tree (Wi-Fi fails, then the freeze), the next boot stalled by the USB stick, EC and device lists; login, network name and serial lines removed |
| `reports/` | audio, GPU and display, power, suspend and Wi-Fi, video: written by AI subagents from this laptop's state and public sources. They mark what is inferred; check before relying on it |

Not in here: the 23 decode cases of `check-video-formats.py` (only in
`docs/video-late-core-2026-12-25.md`), crash dumps (private memory), the
function-key test, the boot reports of the daily tree, the 07:38 NPU run and the
CPU and NPU speeds measured again without the storm (only in
`docs/npu-first-work-2026-12-25.md`). `test-34-summary.txt` ends at 06:22.

Write-ups: `docs/hardware-wrapped-keys-hang-2026-12-25.md`,
`docs/video-late-core-2026-12-25.md`, `docs/npu-first-work-2026-12-25.md`.

## Questions for the Windows side

1. **DisplayPort storm:** review and build the change proposed in
   `docs/displayport-interrupt-storm-2026-12-25.md` (a leaked runtime reference
   in `msm_dp_bridge_detect()`). The interrupt is "video ready", not "PLL
   unlocked" as `reports/power.md` supposed.
2. **Video encoder:** in HP's `qcvss8480.mbn`, what does `venc_c2Start` create
   after the Reorder component, and where does it read the core index?
   `VenusVencFWSesson_VPP_BSE_Init` is a candidate (`reports/video.md`).
3. **Video decoder for daily use:** the late core ID as normal driver
   behaviour for this firmware, the core enabled in the daily tree, the encoder
   not registered, and the posted iris series that fixes ffmpeg
   (`reports/video.md`, section 4).
4. **Wrapped keys:** why does SMC service `0x10`, command 8 not return? Does it
   need HWKM mode?
5. **Suspend on battery:** nothing survives a freeze. `ramoops` and
   `PSTORE_CONSOLE` in the next kernel?
6. **Wi-Fi after a resume:** `0128`/`0129` do not bring it back
   (`docs/runbook-results-34-suspend-2026-12-25.md`).

## For the next kernel and kit

- DisplayPort audio, with the additions in `reports/audio.md`, section 3.
- The fixes for 1 and 3 above.
- FastRPC for llama.cpp: `a56e9d4` with the Queue Monitor patch (`0003-dspqueue-
  add-Queue-Monitor-support-for-newer-CDSP-fi.patch`, repository
  `n1c0la84/book4-edge-linux`, sha256 `1d14621a...`), then
  `./configure --with-config-base-dir=/usr/share/hexagon-dsp`. Better: ported to
  1.0.10, which has the extended mappings.
- Mesa 26.3.3 with OpenCL (`reports/gpu.md`).
