# Linux runbook for kernel -27, December 15, 2026

`-27` moves to qcom-next on Linux 7.4-rc5 (`65efa5be073d`), with 20 more
accepted fixes (`patches/README.md`, "Base move for `-27`"). The device tree
was audited against HP's firmware (`docs/dt-audit-2026-12-15.md`). That
added the shared-rail fix, the touchscreen drive strength and the panel
name. It also took the GPU cap and the SCMI workaround into the test tree.
`-26`'s boots of 2026-11-22 (`docs/runbook-results-26-2026-11-22.md`)
settled the clock and the `i2c5` scan, so those steps are gone. They also
asked for two things, both in `-27`: the PMK8850 ADC driver and HP's USB-A
PHY values in the test tree. The daily entry was not run on `-26`; it comes
first here.

| Change | For | Tested by |
| --- | --- | --- |
| Linux 7.4-rc5 base, 54 carried patches | staying in step with Qualcomm | A1, everything |
| Shared PMIC rails kept on; LDO2_F at HP's 0.936 V | correct rails, and the upstream board series | A1, A2 |
| Panel as `samsung,atna60kj02`; touchscreen bus at HP's 4 mA | matching HP's hardware | A1 |
| `CONFIG_QCOM_SPMI_ADC5_GEN3` | the PMH0110 temperature alarm, deferred on `-26` | A1 |
| Daily tree since `-25`: PMK8850 power key, USB-C repeaters' supplies (never run) | the power key, USB-C full speed | A4, A5 |
| Test tree: GPU OPPs at 1.55 and 1.7 GHz | lifting the 1.35 GHz bring-up cap | B1 |
| Test tree: SCMI without `arm,no-completion-irq` | dropping the polling workaround | B2 |
| Test tree: HP's USB-A PHY values, restored | the A/B comparison `-23` started | A5, B3 |
| Qualcomm's newer WCD9378 jack detection (qcom-next) | the headset | B4 |

"Ubuntu on SSD: previous kernel" boots the kernel installed before `-27`,
which is `-26`. Package sha256: see `patches/README.md`.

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
   Boot "Ubuntu on SSD: previous kernel" (`-26`), or the ACPI entry.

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
       journalctl -k -b | grep -E "temp-alarm|deferred probe pending"

   The second command should print nothing. The third should no longer
   show `pmic@7:temp-alarm@a00: deferred probe pending`. Note anything from
   the first that looks new.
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
    - the Dell receiver plugged straight into each USB-C port, not through
      a hub (on `-26` it went through a hub, which hides the port's own
      full speed);
    - `sudo bash ~/check-usb.sh --ss-stress` for the boot stick on USB-A
      (Linux's PHY values; B3 repeats it with HP's).
6. **Charging:** `sudo bash ~/charging-watch.sh` (unplug and replug).

## B. Test device tree ("Ubuntu on SSD: test device tree")

1. **GPU at 1.7 GHz:** `bash ~/check-dt-audit.sh` again. This time the GPU
   should reach 1700000000 during glmark2, and 1850000000 must not be in
   the available list. Check for these:
    - no GPU fault, hang or recovery lines;
    - no corruption in the picture during glmark2;
    - the keyboard deck afterwards no hotter than on the daily entry.

   For comparison, `-26` scored 14338 at 1.35 GHz.
2. **SCMI without the workaround:** in the same report:
    - `arm,no-completion-irq: absent`;
    - no "timed out" lines;
    - both CPU policies show a higher `cur` when busy than when idle.

   If the boot hangs before the desktop, hold the power button and note
   where it stopped; the daily entry keeps the workaround.
3. **USB-A with HP's values:** `sudo bash ~/check-usb.sh --ss-stress`. The
   report's first lines must now list HP's two values (`0x158`/`0xa0` and
   `0x178`/`0x90`) after "HP PHYC overrides in this device tree", not
   `none`. Compare with A5 (Linux's values).
4. **Headset:** `-26` showed the swap happens before SoundWire, and an alert
   storm when the headset was plugged in. `-27`'s codec driver carries
   Qualcomm's newer jack detection. Check the driver bound:

       journalctl -k -b | grep -iE "wcd9378|sdca" | head -20

   Then run `sudo bash ~/check-headset.sh` with the headphones worn the
   right way round, and plug and unplug once. Note whether the jack state
   changes. Then check for the storm:

       journalctl -k -b | grep -c "MAX_RETRY on alert read"

5. **Suspend, last:** `-26`'s next step. From a text console (Ctrl+Alt+F3),
   run the `-23` runbook's A7 10-minute cycle **with the charger in**. If
   that comes back, repeat it on battery once more. If it freezes, save
   `journalctl -b -1 -k | tail -200 > ~/suspend-freeze-k27.txt` after the
   reboot.

## C. A/V test device tree (optional, after B)

Reboot and choose **"Ubuntu on SSD: A/V test device tree"**. It boots the
`-test-av` tree, which includes the test tree's changes, without the board
command line.
1. A quick check: keyboard, touchpad, Wi-Fi, a sound, the camera, the
   brightness keys. If GNOME's camera app finds no camera, run
   `systemctl --user restart wireplumber` (as on `-26`).
2. Iris, plain test only (no `--mahua` trials on this base; one deadlocked
   the SMMU on `-26`):

       journalctl -k -b | grep -iE "iris|video-codec|mvs0" | tail -20
       sudo bash ~/check-video.sh

3. The external display last: `sudo bash ~/check-display.sh`, with a
   monitor on one USB-C port, then the other. If it hangs, hold the power
   button.

## D. Follow-up after the first `-27` boots (added 2026-12-15)

The first boots (`docs/runbook-results-27-2026-12-15.md`) left two
questions; both need no new kernel. Get the scripts with `git pull` in the
checkout, then run them from there.

1. **Why SCMI times out (test tree).** On the test entry, before anything
   else loads the CPUs:

       bash scripts/linux/glymur-ssd/check-scmi-raw.sh

   It sends single read-only SCMI commands through the kernel's raw mode,
   each with the mailbox interrupt and polled. It counts the CPUCP mailbox
   interrupts, retries with the interrupt pinned to CPU 0, then reloads
   `scmi_perf_domain` and `scmi_cpufreq`. A reply that arrives polled but
   not with the interrupt means the completion interrupt is lost. If the
   reload brings up cpufreq, the 7.6 s boot-time timeouts are the problem,
   not the protocol. Upstream builds `scmi-cpufreq` in, so it talks to the
   firmware right after the mailbox probes; ours is a module that loads
   6.5 s later. Then run it once on the daily entry too, for comparison.
2. **USB-C idle, for the rails (daily entry).** `check-dt-audit.sh`'s
   USB-C step now allows runtime PM on both controllers for the 60 s, which
   the first run did not: dwc3 keeps them awake by default, so they never
   idled. Run `bash scripts/linux/glymur-ssd/check-dt-audit.sh`. It puts
   the old setting back, then asks you to plug a device into each USB-C
   port, if you have one.
3. **Power key, one press logged for two.** On any entry:

       ev=$(grep -A5 'pmic_pwrkey' /proc/bus/input/devices | grep -o 'event[0-9]*' | head -1)
       sudo libinput debug-events --device /dev/input/$ev

   (or `sudo evtest` and pick `pmic_pwrkey`). Press briefly, wait, then
   hold 2 s; note each `KEY_POWER` pressed/released line. Close GNOME's
   dialog between presses. Install `libinput-tools` or `evtest` first if
   missing.

## Hand back

- Which steps you ran, and what A2, B1 and B2 showed. The
  `~/dt-audit-*.txt` files hold most of it.
- Any photographs.
- `~/k27-dark.txt` or `~/suspend-freeze-k27.txt`, if either happened.

B1 and B2 decide two lines of the upstream board series. If both pass, the
GPU cap and the SCMI property leave the daily tree and the upstream form.
