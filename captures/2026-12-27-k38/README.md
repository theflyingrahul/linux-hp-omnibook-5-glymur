# Kernel -38 and linux-next -n3, December 27, 2026

Raw logs for `docs/runbook-results-38-2026-12-27.md`, `docs/collect-39-results-2026-12-27.md`, `docs/audio-dsp-stall-2026-12-27.md` and
`docs/linux-next-results-2026-12-27.md`. Addresses, serial numbers, UUIDs, network names, the
machine ID and the user name are replaced; `audit` lines and the video firmware's version lines
are left out. Files ending in `.xz`: `xzcat FILE`. Times in brackets are seconds since the start.

| Boot | What happened | Kernel log |
| --- | --- | --- |
| `57f57c39` | first tests, no sound, HDMI sound, headset | `kernel/` |
| `06e9c149` | headset again; the boot stick stopped answering after a practice sleep | `kernel/` |
| `9bd42a24` | the audio DSP stopped in practice sleep 4 (76 to 94 s) | `kernel/` |
| `41b476ff` | 62 practice sleeps; the DSP stopped at a volume change (634 s); its restart (1045 s); the reset caused by unbinding drivers (1309 s) | `kernel/` |
| `07462655` | five real sleeps with sound off, one with everything plugged in (`dmesg`, whose times stand still asleep) | `kernel/` |
| `d7d78cf3` | the data for `-39`: power, CPU speed, the DSP test | `collect-39/` |
| `10320fa5` | linux-next with the upstream device tree | `linux-next/` |

| Place | What it holds |
| --- | --- |
| `services/` | sound, login and power services, test markers |
| `tests/` | output of each test script; `test-38-codec-*`: the headset codec's registers; `profile-ab-*`: the two sound profiles compared |
| `dsp-stall/state-during-stall.txt` | sleep counters, interrupts, clocks while the DSP did not answer |
| `dsp-stall/dsp-internal-log.txt` | the DSP's own log from 634.0 s on, decoded from the memory dump, in kernel time |
| `dsp-stall/dsp-power-requests.txt` | only the requests of its audio software |
| `dsp-stall/*.py`, `*.sh` | how that was done. **`rebind.sh` resets the laptop: do not run it** |
| `linux-next/checks.txt` | the unattended checks |
| `linux-next/monitor.txt` | DRM and PHY messages of the monitor on both ports |
| `linux-next/f5.txt` | the backlight time-out during four long presses of F5 |
| `collect-39/power.txt`, `idle.txt` | power on battery; the battery figure in `idle.txt` is wrong (gauge still at full load) |
| `collect-39/votes.txt`, `load.txt` | CPU speed: cores that ask for different speeds; all cores busy, level by level. The raw table is left out, it is in `tests/pdp-table-*` |
| `collect-39/dsp-*` | the audio DSP test: its result, the messages at its end (`.xz`) and a summary of them, made by `dsp-messages.py` |
| `collect-39/41b476ff-journal-to-920s.txt.xz` | **the whole log of the DSP stall**; `kernel/41b476ff-kernel.txt` ends at 17 s |
