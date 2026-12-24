# Video: The Firmware Refuses the One Core That Works, December 24, 2026

Issue #9. Corrects `docs/video-iris-windows-2026-11-06.md`. Sources: HP's
installed display driver (`qcdxkm8480.sys` 32.0.146.0, SHA-256 `23745b26…`)
through Ghidra 12.2, a 20-second recording of that driver's own trace on this
laptop, the power manager (`qcpep8480.sys`), HP's video firmware
(`qcvss8480.mbn`, `video-firmware.3.6-aeb98f00…`, the build Linux loads), and
the Linux source of `-34`. Nothing was written to the hardware.

## Result

Hardware video fails on Linux because the firmware takes this laptop's video
core for a disabled one. Windows uses that same core. The firmware makes the
check only on the command path Linux uses.

## What Windows does here

`d3d11va` decoded a synthetic 1080p H.264 clip without errors while the
driver's trace was recorded (provider `{310a912a-008e-4148-bb92-3db5037b8ca5}`):

- `VedInitVideoCore: … HwCoreId` is `0x100`, core 0, on all three power-ups;
- each of the 231 command batches carries core ID **1**, and the firmware
  logs `HFI_PROP_CORE_ID val:1` and decodes;
- the firmware handles them on its `VenusDX` path.

The driver sends 1 for core 0 and 2 for core 1, the encoding Linux uses. It
powers only `video_cc_mvs0_gdsc`, which the power manager maps to
`0x0aaf8068`, Linux's `video_cc_mvs0_gdsc`. So power, clock and core number
agree between the two systems.

## What the firmware does

At start-up (code at `0xc911b`) it reads `WRAPPER_EFUSE_MONITOR`
(`0xfffb0008` in its own map, wrapper + `0x08`) and keeps two values:

    global + 0xf0 = fuse
    global + 0xf4 = (fuse >> 27) & 3

The second is a mask of disabled cores. Its command path for Linux
(`vDec_SetProperty_c2`, `vDec_Start`, and the encoder's copy) refuses a core
whose bit is set. This laptop's fuse word is `0x88000800`: bit 27 is set, bit
28 is not. So the firmware refuses core ID 1 and accepts 2.

That explains every earlier result:

| Linux | Why |
| --- | --- |
| Qualcomm's Mahua driver (`-26` to `-33`), decode and encode: `0x4000003` ten times | It always sends core ID 1. The same count of ten came with `Configured core 1 is not supported` on `-17` |
| Core ID 2 (`-17`, `-20`, `-26`): accepted, then no frame | The session waits for core 1, whose power status never comes on |

Bit 27 does not mean a removed core here, since Windows runs on core 0 and its
own check for a removed core (socinfo) does not fire. Whether every Mahua chip
has this bit set is not known.

## Corrections to the November note

- Windows uses core 0 with core ID 1 on this laptop, not core 1. The override
  to core 1 exists in the driver but does not apply.
- `0xb0084` is a power-off request, one bit for each core. Windows writes 0
  and waits for the chosen core's status bit. For core 0 on this chip that is
  bit 1 set, then bit 2 clear.

## What follows

### A way around it to try (`-34`, not run yet)

The firmware's decoder for HP's instruction set extensions is not public, but
the wide bundles could be read far enough. They hold a normal 24-bit
instruction next to a wide branch, whose opcodes are numbered in alphabetical
order (`bany` is inferred from that order and from how it is used elsewhere).
`vDec_SetProperty_c2` then does this with the number the driver sends:

    index = (id >> 1) & 1
    if (id & disabled) refuse
    if (id has bits 0 and 1) index = 2
    session->core_index = index      (session + 0x564 and + 0x568)

- 1, 3 and 5 are refused here. 2 gives index 1, the core without power. **4
  passes and gives index 0, the core Windows uses.**
- `vDec_Start` checks again, with a mask made from the stored index, so index
  0 is most likely refused there. This is also why `-17` logged "core 0 is not
  supported" at the start: the property had been refused and the index was
  still 0.
- The disabled-core mask is read in four places only: the property and the
  start, for the decoder and for the encoder. The H.264 and H.265 per-frame
  code (`h264Dec_ForwardPath`, `h265Dec_ForwardPath`) reads the stored index
  again and does not check it.

So the driver can send 2 just before `HFI_CMD_START` and 4 right after it,
before any buffer is queued (`glymur-bringup/0010`,
`qcom_iris.diag_start_core_id`). `sudo bash check-video.sh --late-core` tries
it and compares every frame with the software decode.

Not known: whether the start already ties the session to the second core,
whether the firmware takes a new core ID once a port runs, and whether
anything else uses the number itself. It may fail or hang the video core.

### If it fails

- The fix belongs in the firmware, and HP's laptops load only an image signed
  for them. The alternative is a Linux driver that speaks the Windows path,
  which is a different protocol: the host parses the stream there.
- Not checked: whether Qualcomm's own `vpu36_p4_s7.mbn` has the same rule. The
  Mahua series on the list (v5, 2026-12-16) picks core 0 without a condition,
  so a Mahua board that passes must have another fuse word or firmware.
- Do not run `check-video.sh --mahua` again: its trials use core ID 2, and one
  of them hung the laptop on `-26`.
