# Kernel -38: every open item, December 27, 2026

Base: qcom-next `8f886faff6c7`, fetched today, still the newest. **Built (package
sha256 `8a02b66c…`), but nothing here has run on the laptop yet.** Reasons and sources: `docs/windows-answers-2026-12-27.md`.

## Changed

| # | Item | Change | Where |
| --- | --- | --- | --- |
| 1 | Standby takes 0.6 W, Windows 0.2 W | the charger firmware is told when standby begins and ends, as on Windows | `backports/0164`, `0165` (Qualcomm, posted), `0166` (ours) |
| 2 | Waking takes 4 to 7 s | the Wi-Fi firmware stays up in sleep, as on Windows | a NetworkManager setting from `install-from-usb.sh` |
| 3 | Wi-Fi ends sleeps by itself | one cause fixed: a cancelled scan is completed before the sleep. The reason of any other wake is now logged | `0170`, `CONFIG_ATH12K_DEBUG` |
| 4 | Freeze when sleeping during a Wi-Fi repair | such a sleep is refused, for 30 s at most | `0169`; two oopses of a repair: `0167`, `0168` (posted) |
| 5 | The two PCIe links resume one after the other, 0.3 s each | at the same time | `0181` |
| 6 | No sound over HDMI | both ports, each with its own stream | device tree, topology, sound profile |
| 7 | The headset is missing in the desktop | headphones and microphone with their own streams; they appear when the jack reports them | topology, sound profile |
| 8 | Pops at the end of a sound | the amplifier goes off before its gain changes; Windows' two register writes around the start | `0171` |
| 9 | Hardware video needs driver options | none needed any more | `0179` |
| 10 | The encoder hangs the video firmware when stopped early | the drain waits until it can finish; firmware that stops answering is restarted | `0180`; `0172` to `0176` (Dmitry Baryshkov, posted) |
| 11 | `ffmpeg` stops at a change of resolution | the end of a sequence is no longer reported as the end of the stream | `0177`, `0178` (Dmitry Baryshkov, posted) |
| 11a | Deadlock when a DisplayPort monitor goes away; a clock error when a USB-C PHY does not start | two posted fixes | `0182`, `0183` |
| 12 | Three device trees | one full tree, with the 15 proven reserved pins, the headset, video and the amplifiers' feedback. The fallback stays; the test and pin-test trees are gone | `dts/qcom/` |
| 13 | Idle power: the memory monitor interrupts the CPUs 2,600 times a second | every 1000 ms instead of 2 ms; about 0.5 W with an idle desktop (`-31`). It only reports what the hardware has chosen, so nothing gets slower | `glymur-memlat.timer` |
| 14 | Cameras missing in GNOME | the user joins the group `video`, so a race at login no longer matters. Any session of that user can then open the cameras | `install-from-usb.sh` |
| 15 | Failed backlight service at every boot | masked; the EC ignores what it writes | `install-from-usb.sh` |
| 16 | Measured wakes were 0.5 s too long | the kernel's own time printing is off unless asked for (`--times`) | `check-suspend.sh` |

## Not fixed yet: a test must record the cause first

| Item | Why | Step of `test-38.sh` |
| --- | --- | --- |
| The CPU does not follow Linux's speeds | Windows uses other registers, listed in a table in memory. A driver needs that table | `cpu` |
| Pulling out the headset is not seen | the codec's events are known only from a trace. Qualcomm's posted fix (patchwork 15057762) is already in `-36` and `-37` and is not enough | `headset` |

## Cannot be fixed in Linux

- **The keyboard wakes the laptop only with a held key** (about a tenth of a second or more).
  The EC decides that. Holding a key for half a second should work every time.
- **The first character in the lock screen's password field** is the key that woke the
  laptop. GNOME does this; Ctrl types nothing.

## Left open on purpose

| Item | Why |
| --- | --- |
| Speaker volume cap | needs the DSP's speaker protection, still in review upstream |
| Left/right swap and noisy headset microphone | need a jack that works first |
| USB controllers never sleep while the laptop is awake | first measure: `check-idle.sh`, `docs/device-power-2026-12-27.md` |
| Changing the speed of the SSD's link | qcom-next's series stopped all disk access every one to two seconds; off since `-22` |
| Power with everything connected, and under full load | never measured in a comparable way: `check-power.sh`, `docs/power-comparison-2026-12-27.md` |
| CPU governor and boost | `ondemand` today; worth comparing with `schedutil` once the CPU follows Linux at all |
| Watchdog | the first load could hang the laptop; by hand, with work saved |
| Audio DSP that stops answering | cause unknown; since `-37` it costs only the sound |
| TPM, power limits, keyboard backlight level, NPU library | unchanged, see `docs/hardware-gaps-2026-12-25.md` |
| EC driver, v3 | ready; waits for 7.5-rc1, about January 3 |

## Checked

- All changed files compile with `W=1` and no new warning (GCC 15.2).
- A fresh `prepare-qcom-next-glymur.sh` gives the same source as the build tree.
- Both device trees pass the pin check: 28 pins used and 15 reserved, 24 and 18 in the
  fallback.
- The topology's IDs are unique, and the unchanged source still gives the installed file.
- The sound profile parses; its devices can only be tried on the laptop.
