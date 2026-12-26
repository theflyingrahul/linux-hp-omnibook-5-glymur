# Results of -36: a Register Read Hangs, the Encoder Starts, December 26, 2026

`7.4.0-glymur-36`, runbook `docs/linux-runbook-36-2026-12-25.md`. Logs on the
laptop: `/var/log/glymur/test-36-*`, not yet copied to `captures/`.

| Step | Result |
| --- | --- |
| panel | pass: the controller suspended in all three blanks |
| monitor | pass: suspended after unplugging, 0 interrupts in 5 s; errors while unplugging, see below |
| speakers | 10 of 10 tries clean, 2 feedback inputs; the answer about the tone was not recorded as "y" |
| jack | fail: plugging in is detected (mode 3), unplugging is not, the jack stays "off", 2247 alert retries |
| suspend | **not tested**: refused by the headset driver on December 25 |
| video | **the H.264 encoder works** (second run, `v4l2-ctl`); decoding still works |
| hwkey | **froze the laptop** |
| ramlog | not decided |
| pins | not run |

## The freeze: `hwkey`

The step started 39 s after boot. The module loaded, and the log ends at "if
this is the last line, reading the registers hung the laptop". The journal ends
at the module load, without a crash record.

Which of the five registers it was is not known, because the output is only
shown after all of them. The kernel's ICE driver had read the version at boot
and reported HWKM v2, so the key manager's own registers (`0x9000`, `0x9004`),
which it does not read in this mode, are the likely ones (inferred). "Clocks on"
in the log is what the module believes, not a measurement.

With the hang of "generate" on `-34` that makes two hangs on the crypto engine
of the UFS block, which this laptop does not use. **Do not run `check-hwkey.sh`
again in any mode.** Hardware-wrapped keys through this engine are closed.

## "suspend HUNG" was wrong

The summary says so, but the laptop shut down cleanly on December 25 after the
refused sleeps. `test-36.sh` took every unfinished step of an earlier boot for a
hang, and saved the log of an unrelated boot with it. It now looks for a clean
shutdown in the boot the step started in, and repeats the step in that case.

## The H.264 encoder works

With the ARP buffer at 409,600 bytes the firmware no longer refuses the start
(`venc_c2Start(3951)` is gone). It went to core 0 ("Core changed from 1 to 0")
and worked through a series of frames. No hang and no SMMU fault. So the reading
in `docs/video-encoder-arp-2026-12-25.md` holds: the buffer was too small.

"No encoded frames" does not say anything about the encoder: `ffmpeg` crashed
(segmentation fault, after a warning about time stamps) before it finished the
file. `check-video.sh` now encodes with `v4l2-ctl`.

**Second run, 18:23, a fresh boot:** exit 0, no firmware error, hang or SMMU
fault, 59 frames that decode. The script's PSNR of 10.3 dB was a fault of the
test: iris pads the buffers to 736 lines, `v4l2-ctl` fills whole buffers from
the file, and the file had 720 lines a frame. So the encoder was given shifted
pictures, and the file was enough for only 58.7 buffers, hence 59 frames.
Compared with what it was really given, the frames looked at are right: 43 to
62 dB in brightness. `check-video.sh` now pads the input; that has not run yet.

More tests the same day, HEVC and 4K among them, and the reason for `ffmpeg`'s
crash: `docs/video-encoder-works-2026-12-26.md`.

## Smaller points

- **Unplugging the monitor** logged a failed DisplayPort prepare (`-107`),
  vblank and frame-done timeouts for about 0.4 s. The step does not check for
  these.
- **RAM log:** nothing was left after a clean restart nor after this freeze.
  `--keep-ram` only took effect in the suspend step, which did not run on
  December 26, so the firmware was free to clear the RAM. `test-36.sh` now also
  applies it to the `ramlog` restart.

## Next

1. Test device tree, headset and USB-C unplugged:
   `sudo bash ~/test-36.sh --again suspend --keep-ram`
2. "Ubuntu on SSD": `sudo bash ~/test-36.sh --again ramlog --keep-ram`
3. "Ubuntu on SSD: pin test".

For the next kernel: the larger ARP buffer (`patches/kernel/drafts/0004`), the
headset alert, and an error in the headset driver must not refuse a sleep.
