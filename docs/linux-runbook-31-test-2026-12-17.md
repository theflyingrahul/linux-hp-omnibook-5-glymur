# Linux runbook: `-31` on the test device tree, December 17, 2026

`-31` is installed and its daily tree passed
(`docs/runbook-results-31-2026-12-17.md`). The test tree adds only the
headset codec and Iris to the daily tree. Nothing new to install: boot
**"Ubuntu on SSD: test device tree"**. Steps 1 to 3 are safe; 4 can freeze
the laptop and 5 crashes it on purpose, so they come last. The boot stick
stays in the USB-A port.

## 1. Speakers and USB-C plugging, right after login

On `-31`'s second boot the WSA SoundWire bus logged two clashes and a
write-FIFO overflow, each within 2 s of a USB-C plug or unplug, and then
both amplifiers dropped off the bus. The plug test afterwards was
inconclusive because the amplifiers were already gone. So this runs first,
before anything is plugged or played.

1. Nothing in the USB-C ports yet (charger and hub out). Check the
   amplifiers are on the bus and the log is clean:

       for d in /sys/bus/soundwire/devices/sdw:1:0:0217:0204:00:*; do echo "$d $(cat $d/status)"; done
       journalctl -k -b | grep -E "6c80000|wsa884x" | grep -v ASoC

   **Expect** both `Attached` (`UNATTACHED` already: note it and skip to 3).
2. Play a short tone (both, left, right), then start a watcher in a second
   terminal:

       journalctl -k -f -o short-monotonic | grep --line-buffered -E "soundwire|swrm|wsa884x|USB disconnect|usb [0-9]-1: new"

   With the USB-C stick: unplug and plug it three times in each port, 10 s
   apart, then the charger once in each port. After each step, the
   amplifier status again. Then play the tone once more.

   **Result:** whether `clsh`, `unknown interrupt` or `write overflow` lines
   follow the plug events, and whether the amplifiers stay `Attached` and
   the tone still plays.

## 2. Headset

`-30` added two stable SoundWire fixes (Glymur's unset port offsets were
written into the port registers). The headset codec sits on `swr1`/`swr2`
and has not been tried since (`-28`: jack detection, the button and the
microphone failed, an alert storm, left/right swapped per stream).

    journalctl -k -b | grep -iE "wcd9378|sdca" | head -20
    sudo bash ~/check-headset.sh

Headphones worn the right way round; plug and unplug once. Then:

    journalctl -k -b | grep -c "MAX_RETRY on alert read"

## 3. Iris

    bash ~/check-video.sh

`-26` ended in firmware error `0x4000003` on H.264 sessions; no change is
expected, the log is for the record.

## 4. Suspend, with the charger in

From a text console (Ctrl+Alt+F3, log in):

    sudo bash ~/check-suspend.sh --console

It runs a `pm_test` pass, then three supervised cycles (RTC alarm, lid,
power button; for the power button, hold it about a second, since short
taps never reach the PMIC). `-26` came back four times on AC and froze on
the 10-minute drain on battery. Answer **no** when it asks to leave suspend
unmasked. If it freezes: photograph the screen, hold the power button, boot
"Ubuntu on SSD", and save
`journalctl -b -1 -k | tail -200 > ~/suspend-freeze-k31.txt`.

## 5. EFI pstore crash test, last

Save your work, then:

    sudo sync; echo c | sudo tee /proc/sysrq-trigger

Hold the power button, boot "Ubuntu on SSD", then:

    sudo ls -l /var/lib/systemd/pstore/*/
    ls /sys/firmware/efi/efivars | grep -c dump-type

**Pass:** a directory whose `dmesg` ends with the `sysrq` crash, and 0
variables left. This decides whether a crash on the linux-next boot can be
recovered (its `-n2` builds `EFI_VARS_PSTORE` in; `-31` has it as a module,
loaded only after the root file system is up, so for `-31` this tests a
late crash).

## linux-next `-n2` (when built, on the Windows-side build server)

`scripts/linux/build-next-glymur.sh` now forces `CONFIG_DRM_EFIDRM=y` and
`CONFIG_EFI_VARS_PSTORE=y`: `-n1` had no console (linux-next has no
`SYSFB_SIMPLEFB`), so its black screen says nothing about where it stopped.
Install with `install-from-usb.sh` as before. At GRUB, on "Ubuntu on SSD:
linux-next, upstream device tree (test)", press `e` and change `loglevel=4`
to `loglevel=7` (nothing is written to the stick). Photograph the last
screen if it stops; after 2 minutes, hold the power button, boot "Ubuntu on
SSD" and check `/var/lib/systemd/pstore/`.

## Hand back

Step 1's lines and amplifier states; whether the tone played before and
after; step 2's output and the storm count; the logs under
`/var/log/glymur/` and `~/glymur-logs/`; photographs.
