# Video Encoder: One Buffer Is Too Small, December 25, 2026

**Tested on December 26: right about the buffer, too high on the size. 360,448
bytes are enough:** `docs/video-encoder-works-2026-12-26.md`.

Issue #9. Why hardware encoding fails on `-34`, read in HP's video firmware
(`qcvss8480.mbn`, `video-firmware.3.6-aeb98f00`) and compared with the logs in
`captures/2026-12-25-k34/` and Qualcomm's downstream driver
(`qualcomm-linux/video-driver`, `1875fc182b`). **Not tested on the laptop yet.**

## Result

The firmware sets the encoder up for two video cores and cuts its working
buffer "ARP" into pieces for both. Linux always gives 204,800 bytes, the size for
one core. The pieces do not fit, and the firmware gives up without a message.

The guess in `docs/video-late-core-2026-12-25.md`, that the start fails because it
touches the core without power, is most likely wrong: the failing step only
divides memory.

## How it was found

The code is Xtensa with instruction bundles that Ghidra cannot decode. Calls
inside bundles were recovered from several hundred calls whose target is known
(the two log functions), so the call graph is complete enough to follow.

1. `venc_c2Start` loads the settings, takes over the buffers, then calls
   `VenusVencCodecLoadResources`. The log has its first message
   (`LOAD_RESOURCES`) and all components up to "Reorder", but not the next step's
   (`SESSION_START`). So it fails inside `VenusVencFWSessonInit`.
2. After "Reorder ... created" that function takes pieces out of the buffers. If
   one does not fit, it returns 0 without a message. That becomes the error of
   `venc_c2Start(3951)`.
3. The bin, line, motion-vector and reference buffers are compared with the
   firmware's own numbers before that. One that is too small stops the start
   before `LOAD_RESOURCES`, and that message is there every time, so they passed.
   **The size of ARP is worked out as well, but never compared.**
4. ARP is cut in two loops of pieces, which run once, or twice if the session is
   set up for both cores.

## The numbers

With `A` and `B` for the two kinds of pieces, the loops need:

| Case | Bytes |
| --- | --- |
| one set | 5 A + 2 B |
| two sets, first form | 2 (2 A + 2 B) |
| two sets, second form | 2 (5 A + 2 B) |

Qualcomm's driver for this generation (`iris36`) asks for 204,800 bytes, or
360,448 "if dual core encoding" is on. Both fit exactly with A = 8,192 and
B = 81,920. The second form then needs **409,600**.

That the session has two sets is in the log of the 13 encoder starts that got
this far: 26 times "VPPSG" and 24 times "VSPAP" (the kernel drops some firmware
messages), against 13 times "Worker" and "Reorder". Linux did not ask for it: it
sends a normal GOP (59), no layers and no lossless mode, the cases for which
Qualcomm's driver uses two cores.

## Not known

- Why the firmware makes two sets here. The line and motion-vector buffers pass
  with the sizes for one core, so it is not Qualcomm's full two-core mode.
- **Whether it will send frames to the second core, which has no power here.** The
  encoder can change cores between frames ("Core changed from %d to %d"). If it
  does, the video core most likely hangs. On `-26` a trial with the second core
  hung the whole laptop.
- The sizes A and B were not read in the firmware. They follow from its loops and
  Qualcomm's two numbers.
- Whether other Mahua laptops are affected. Upstream has the small size only.

## The test

`glymur-bringup/0012`: `qcom_iris.diag_enc_arp_size` (0: as before). With it in
the kernel, `check-video.sh --late-core` sets 409600 for its last step, the H.264
encode, and counts the frames that decode. Needs a new kernel (not in `-35`), the
test device tree and saved work.

- It works: a driver patch with the larger size for `vpu36`, and a report to the
  Mahua thread.
- The same silent error: the ARP explanation is wrong.
- A hang: the second core is really used, and the encoder has to stay hidden.
