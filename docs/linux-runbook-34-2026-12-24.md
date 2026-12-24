# Linux runbook for kernel -34, December 24, 2026

`-34` is `-33` on qcom-next's newest snapshot (`8f886faff6c7`, tag
`qcom-next-7.4-20261224.1`, still final Linux 7.4) with eleven more patches,
nine of them for suspend and Wi-Fi (`docs/upstream-check-2026-12-24.md`), and small
fixes to the EC driver before its v3 is sent upstream. One is a switch for a
hardware video experiment. Package sha256 `3f365c77…`
(`patches/README.md`).

What it should change: on `-33` the Wi-Fi firmware once did not start on
resume. The screen stayed dark for about 114 s and Wi-Fi was gone until a
reboot (`docs/runbook-results-33-2026-12-24.md`). On `-34`:

- the dark wait is at most about 10 s;
- if the firmware still does not start, the driver tries again in the
  background and at every later resume;
- the log says what state the chip was in.

The failure came once in five suspends, so a few good cycles do not prove it
gone. The recovery itself has never run on hardware.

Until this is tested, keep suspend masked on `-33`
(`sudo systemctl mask sleep.target suspend.target`).

## Install

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

If you installed this kit before December 25, run it once more: it skips the
kernel and adds the NPU programs and the two new checks. Steps already done
stay done.

Eject the stick's volume in Files and reboot into **"Ubuntu on SSD"**.
"Ubuntu on SSD: previous kernel" boots `-33`.

**If the screen stays dark** or nothing responds after 2 minutes, hold the
power button, boot the previous kernel and save
`journalctl -b -1 -k > ~/k34-dark.txt`. The panel's PHY patch was moved to
reworked code for this kernel, so this is the first thing to watch.

## Test

One command, the same on every boot:

    sudo bash ~/test-34.sh

It does what is left on this boot, judges the results itself, says what to
boot next, and restarts or powers off when you press Enter. `--status` shows
what is done; `--again STEP` repeats one step.

| Boot | What it does | What you do |
| --- | --- | --- |
| 1. "Ubuntu on SSD" | panel, Wi-Fi, battery, log, a list of devices, EC, a wrapped key; then suspend | connect Wi-Fi, unplug an external monitor, save your work. In the three sleeps press a key; close the lid once for 2 minutes. Then press F5, F9 and F11 |
| 2. "... test device tree" | the key after a restart; hardware video | nothing. If the video core hangs, it asks for another restart and goes on with the next trial |
| 3. power off, wait 30 s, "Ubuntu on SSD" | the key after a power-off; the TPM, read-only; the NPU (one to two minutes) | have the BitLocker recovery key somewhere other than this laptop, and answer its one question |
| 4. Windows | | does it start without asking for the recovery key? |

- Boot 1 takes about 10 minutes, most of it suspend. Its first five rounds
  come back by themselves after about 10 s each.
- **If the screen stays dark after waking, wait 30 s** before you touch the
  power button. A step during which the laptop had to be switched off is
  recorded as hung and not repeated by itself.
- If the TPM step stops or hangs, do not repeat it. Restart and start Windows.

- **Expect the first of the three sleeps to end by itself** after a second or
  two: every lid-open sleep did since `-26` (`docs/suspend-review-2026-12-25.md`).
  The script then switches the lid's wake-up off for the other two. Wake those
  with a key. The result will read FAIL for that first sleep; that is known and
  not `-34`'s fault.
- Suspend is masked again after this test. It stays enabled only once the 10
  minutes on battery pass (below).

## What is tested, and why

Only what changed since `-33`:

| Changed | Test |
| --- | --- |
| eDP PHY patch on new code, display planes | 24 bpp, also after a blank |
| `ath12k`, MHI and PCIe patches, `ath12k` rework | 100 pings; five driver suspend rounds without sleep, four sleeps |
| EC driver v3: F11 dropped, read errors returned | LEDs, timeout, backlight level, sensors; F5, F9 and F11 after the suspends |
| battery threshold errors | the present limit is written back |
| hardware video switch (`docs/video-iris-firmware-2026-12-24.md`) | `check-video.sh --late-core` |
| new: wrapped keys (`docs/hardware-wrapped-keys-2026-12-24.md`), TPM (`docs/tpm-2026-12-24.md`) | `check-hwkey.sh`, `check-tpm-read.sh` |
| new, 2026-12-25: the first real work on the NPU; which devices have no driver (`docs/hardware-gaps-2026-12-25.md`) | `check-npu-run.sh`, `check-devices.sh` |

Left out, verified up to `-33` and unchanged since: speakers, microphones,
headset, USB, GPU, thermal zones, clock, charging, the LEDs seen by eye,
the function-key lock. Their
scripts are still there for when their code changes.

## Optional, another day

- **An external monitor:** the code that hands display planes from one screen
  to another changed. If you use one anyway, note flicker or a dark screen when
  you plug it in. If it is plugged in during boot 1's first checks, the script
  looks at it.
- **The 10-minute sleep on battery** froze `-21`, `-26` and `-31`, perhaps
  through the same Wi-Fi wait: `sudo bash ~/check-suspend.sh --drain`. After
  opening the lid, wait at least 30 s before you force it off, and note how long
  you waited and whether the power LED was on.
- **Wrapped keys without power** to their block, which may hang the laptop:
  `sudo bash ~/check-hwkey.sh --unpowered`.
- If the wrapped-key step said that no key could be generated: at the GRUB menu
  press `e`, add `qcom_ice.use_wrapped_keys=1` to the `linux` line, start, and
  run `sudo bash ~/check-hwkey.sh --new`.

## Hand back

- `/var/log/glymur/test-34-summary.txt` and the other new files there. Keep
  `tpm-read-*.txt` out of the repository.
- How Windows started, and anything you noticed.
