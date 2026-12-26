# Before Kernel -37: Upstream, Windows and the Open Questions of -36, December 26, 2026

What was compared before `-37` was built, and what came of it. Nothing here has
run on the laptop yet, except where it says so.

## Posted patches

Base: qcom-next `8f886faff6c7`, still the newest (fetched December 26). Also
read: linux-next `next-20261221` and Patchwork (arm-msm, wireless, MHI, sound,
media, PCI, USB, PHY, PM, dri, platform-x86) since December 1.

**Taken:**

| Patch | State | Why |
| --- | --- | --- |
| Lee Jones, "soundwire: qcom": check `clk_prepare_enable()`, serialise the interrupt mask, stale broadcast interrupt | linux-next | the bus driver read registers although its clock had been refused, see below |
| Gopi Kanala, "soundwire: qcom: force runtime suspend across system sleep", v4 (4 patches) | posted December 13 | replaces the early version in qcom-next, see "Silent speakers" |
| Yong Zhang, "q6apm/q6prm: publish driver data with release semantics" | mainlined | next to our change |
| Birk Skyum, "ath12k: don't count a vdev restart as a started vdev" | linux-next | 3 s stalls after the access point changes its bandwidth |

**Seen, not taken:**

- Shawn Guo, "soundwire: qcom: Stop accessing the controller while the audio DSP
  is down" (December 16): for a DSP that restarts. Ours stays up and does not
  answer. It confirms that such an access can reset the machine (Yoga Slim 7x).
- Gourav Kumar, "media: iris" fixes v2 (December 22) and Dmitry Baryshkov's 26
  patches (December 18, the format change that upsets `ffmpeg` among them): for
  a later kernel; the video core is only on in the test tree.
- Yongxing Mou, "drm/msm/dp: power down the sink before turning off the link", and
  Gianfranco Mariotti's DisplayPort series v4: new, not reviewed. The second
  changes the same code as our `0016`.
- Xin Liu, "qcom-memlat: Forward the min/max frequency limits to CPUCP" (RFC).

## Silent speakers

On `-36` the speakers were silent after about 180 practice sleeps, 60 of them
with a stream left open on purpose. qcom-next carries an early version of
Gopi Kanala's patch that always forces the SoundWire controller to suspend. The
text of his v4 says that this "left the speakers silent after resume on Glymur
CRD" when a stream was open, and v4 no longer does it then. **Most likely the
same fault; not proven.** `test-37.sh` repeats the 30 rounds and asks for a tone.

## The audio DSP that stops answering

`upstream/qcom-next/0017` (ours, not posted): after one request without an
answer, `q6prm` refuses further ones at once, and tries again after 1, 2, 4 and
up to 16 minutes. Sound is lost, the desktop is not. It was not enough alone: the
SoundWire driver ignored a refused clock and went on to its registers, which Lee
Jones' patch ends, and its wake-up interrupt would then have fired without end
(`backports/0163`, ours).

## The encoder's buffer

Read in HP's video firmware, to see whether our way around the disabled-core
check (core ID 2 while a port starts) is what makes the larger buffer necessary.
**It is not:**

- `VenusVencFWSessionLoadConfig` takes the two-core path only for core index 2,
  that is both bits of the core ID. We send 2 or 4, one bit.
- On the one-core path it then sets a flag for two sets on every chip whose
  hardware version is not `0x80510000`. `VenusVencFWSessonInit` creates two VPPSG
  and VSPAP parts for that flag, as our logs show, and cuts the ARP buffer twice.
- Windows' driver knows two chips of this generation, `0x80510000` and
  `0x80520000`. That the first is Glymur and the second Mahua is inferred.

So the driver now uses 360,448 bytes on the one-core variant (Mahua) and leaves
Glymur as it is (`upstream/qcom-next/0018`). No buffer size was found in Windows'
driver; its encoder uses another command path.

**The core ID stays a debug option.** Windows and Qualcomm's posted driver both
send ID 1; HP's firmware refuses that only on Linux' path. The question is on the
Mahua thread since December 24, without an answer. Our 4 and 2 are a trick, not a
fix, so hardware video stays off in the daily tree.

## Wi-Fi after sleep

`backports/0131` is new. The start without the boot loader's event never worked,
so the 5 s wait for it is gone: the chip is reset after 1 s, and up to twice.

The four warnings about an interrupt enabled twice have a cause in the code: when
the firmware crashed during a start in resume, the crash callback queued the
driver's full reset beside it, and both used the same MHI structures. The resume
now handles such a crash itself.

## A headset no longer refuses sleep

The SDCA function driver resumed the codec before every sleep and gave up the
whole sleep if that failed. It now goes on (`upstream/qcom-next/0019`). Why the
codec stops answering, and why unplugging is not seen, is still open.

## The EC's first transfer after a sleep

`GPI transfer failed: -5` in 9 of 10 battery sleeps is the EC, not our driver and
not the controller: on battery HP's firmware goes into a deeper sleep of its own
about 10 s after standby, and the first transfer only wakes it
(`docs/windows-firmware-study-2026-12-25.md`, section 3). The driver repeats the
command. The two error lines come from the I2C driver and stay.

**EC v3 is not sent yet.** The driver was read again: no new fault. It still needs
one `check-ec.sh` after battery sleeps (in `test-37.sh`) and a rebase on 7.5-rc1,
due about January 3.

## CPU speed

The write-up of `-36` left open whether the top speeds of 3.08 and 3.45 GHz come
from the many suspends. They do not: on `-34`, on battery and in a boot without a
sleep, the same cores ran at 3.06 and 3.43 GHz
(`captures/2026-12-25-k34/reports/power.md`). New on `-36` is only that lower
requests were ignored as well. `check-cpu-clock.sh` on a fresh boot decides that.
