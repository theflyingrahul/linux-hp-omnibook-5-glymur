# Linux runbook for kernel -27, December 15, 2026

`-27` moves to qcom-next on Linux 7.4-rc5 (`65efa5be073d`), with 20 more
accepted fixes (`patches/README.md`, "Base move for `-27`"). `-25` and `-26`
were never booted, so this is also the first boot of everything they
brought. That includes the PMIC rails Linux now controls through
`glymur-cob.dtsi` (`docs/regulators-cob-2026-12-15.md`), checked in the
device tree audit (`docs/dt-audit-2026-12-15.md`). Package sha256
`39715d34…`, staged on the USB stick on 2026-12-15.

| Change | For | Tested by |
| --- | --- | --- |
| Linux 7.4-rc5 base, 54 carried patches | staying in step with Qualcomm | A1, everything |
| PMIC rails from `glymur-cob.dtsi`; shared rails kept on; LDO2_F at HP's 0.936 V | correct rails, and the upstream board series | A1, A2 |
| Panel as `samsung,atna60kj02`; touchscreen bus at HP's 4 mA | matching HP's hardware | A1 |
| From `-25`: eDP v8 power-on fix ported to 7.4's PHY code; daily tree with the PMK8850 power key and the USB-C repeaters' supplies | the panel, the power key, USB-C full speed | A1, A5 |
| Test tree: GPU OPPs at 1.55 and 1.7 GHz | lifting the 1.35 GHz bring-up cap | B1 |
| Test tree: SCMI without `arm,no-completion-irq` | dropping the polling workaround | B2 |
| Test tree, from `-24`/`-26`: PMK8850 RTC as `rtc1`, headset node for 7.4, `i2c5` scan, HP's USB-A PHY values | the clock, the headset, the USB-A repeater | B3–B6 |
| A/V tree, from `-24`: Qualcomm's Mahua Iris | video | C |

"Ubuntu on SSD: previous kernel" boots the kernel installed before `-27`.
That is `-23` or older, unless `-26` was installed and never booted.

## Install (on the installed kernel, now)

From the USB stick's `glymur-tools/kernels/` directory:

    bash install-from-usb.sh

It checks every file against `SHA256SUMS`, installs `7.4.0-rc5-glymur-27`
and copies the check scripts (`check-dt-audit.sh` is new) to your home
directory. Eject "UBUNTU 26_0" in Files, then reboot into **"Ubuntu on
SSD"** (the daily device tree).

**If the screen stays dark** or nothing responds after 2 minutes:
1. Hold the power button.
2. Boot "Ubuntu on SSD: fallback, firmware display (minimal device tree)".
   It does not use the eDP PHY, but it has the same rails. Then run:

       journalctl -b -1 -k > ~/k27-dark.txt

3. If the fallback does not boot either, the rails are the first suspect.
   Boot "Ubuntu on SSD: previous kernel", or the ACPI entry.

## A. Daily device tree ("Ubuntu on SSD")

1. **The basics on 7.4-rc5:**
    - the newest boot report reads `7.4.0-rc5-glymur-27`:

          sudo less "$(ls -t /var/log/glymur/boot-*.txt | head -1)"

    - the panel, keyboard, touchpad, touchscreen and Wi-Fi work;
    - a sound plays on the speakers, and the microphones record;
    - GNOME runs on the GPU (`bash ~/check-mesa.sh`).

   Then:

       journalctl -k -b -p warning | grep -vE "dummy regulator|failed to set target rate" | head -60
       journalctl -k -b | grep -E "UBSAN|Unbalanced|Oops|BUG:|WARNING:" | head

   The second command should print nothing. Note anything from the first
   that looks new.
2. **The device tree audit:**

       bash ~/check-dt-audit.sh

   It asks for sudo once, then:
    - lists the rails;
    - asks you to unplug both USB-C ports, then waits a minute;
    - reads 1 GiB from the NVMe and asks whether the panel still looks
      normal;
    - runs glmark2 while watching the GPU clock;
    - loads all CPUs for 5 s.

   It saves `~/dt-audit-<time>.txt`. On this entry the GPU should top out
   at 1350000000 and SCMI should report `arm,no-completion-irq: set`.

   **What to look for:**
    - `vreg_l2f0` at 936000 µV;
    - the rails listed in `docs/dt-audit-2026-12-15.md` as kept on show
      `enabled`;
    - "NVMe read OK", with no NVMe, PCIe or eDP lines after the unplug.
3. **EC events:** press F5 (also hold it for 3 s), F6, F9, the brightness
   keys and Left Shift+Fn a few times each, quickly. Every key should still
   work at the end, and this should print nothing:

       journalctl -k -b | grep -E "cannot (read|clear) EC event"

4. **The power key:** a short press does nothing visible; a hold shows
   GNOME's power dialog. Check the press reached Linux:

       journalctl -b | grep -i "power key"

5. **USB:**
    - the USB-C stick and the Dell receiver in each USB-C port, with
      `sudo bash ~/check-usb.sh` after each (full speed on USB-C);
    - `sudo bash ~/check-usb.sh --ss-stress` for the boot stick on USB-A.
6. **Charging:** `sudo bash ~/charging-watch.sh` (unplug and replug).

## B. Test device tree ("Ubuntu on SSD: test device tree")

1. **GPU at 1.7 GHz:** `bash ~/check-dt-audit.sh` again. This time the GPU
   should reach 1700000000 during glmark2. 1850000000 must not be in the
   available list. There must be no GPU fault, hang or recovery lines.
   Watch the picture during glmark2 for corruption, and touch the keyboard
   deck afterwards: it should be no hotter than on the daily entry.
2. **SCMI without the workaround:** in the same report:
    - `arm,no-completion-irq: absent`;
    - no "timed out" lines;
    - both CPU policies show a higher `cur` when busy than when idle.

   If the boot hangs before the desktop, hold the power button and note
   where it stopped; the daily entry keeps the workaround.
3. **The clock measurement:** with Wi-Fi connected, run
   `sudo bash ~/check-rtc.sh`, and note your phone's time when it runs. It
   only reads; answer `n` if it offers `set-local-rtc`.
4. **Headset:** first check that the SDCA driver bound:

       journalctl -k -b | grep -iE "wcd9378|sdca" | head -20

   Then run `sudo bash ~/check-headset.sh` with the headphones worn the
   right way round. It plays the left tone in six streams; answer left or
   right after each. Note whether the jack state changes when you plug and
   unplug: `-27`'s codec driver carries Qualcomm's newer jack detection.
5. **The USB-A repeater scan:** `sudo bash ~/check-usb.sh --repeater`
   (read-only, about a second).
6. **Suspend, last:** the `-23` runbook's A7, from a text console
   (Ctrl+Alt+F3), with the 10-minute drain cycle on battery. If it freezes,
   save `journalctl -b -1 -k | tail -200 > ~/suspend-freeze-k27.txt` after
   the reboot.

## C. A/V test device tree (optional, after B)

Reboot and choose **"Ubuntu on SSD: A/V test device tree"**. It boots the
`-test-av` tree, which includes the test tree's changes, without the board
command line.
1. A quick check: keyboard, touchpad, Wi-Fi, a sound, the camera, the
   brightness keys.
2. Iris with Qualcomm's Mahua data (v4 node):

       journalctl -k -b | grep -iE "iris|video-codec|mvs0" | tail -20
       sudo bash ~/check-video.sh

   Only if that fails, run `sudo bash ~/check-video.sh --mahua`.
3. The external display last: `sudo bash ~/check-display.sh`, with a
   monitor on one USB-C port, then the other. If it hangs, hold the power
   button.

## Hand back

- Which steps you ran, and what A2, B1 and B2 showed. The
  `~/dt-audit-*.txt` files hold most of it.
- The phone time from B3.
- Any photographs.
- `~/k27-dark.txt` or `~/suspend-freeze-k27.txt`, if either happened.

B1 and B2 decide two lines of the upstream board series. If both pass, the
GPU cap and the SCMI property leave the daily tree and the upstream form.
