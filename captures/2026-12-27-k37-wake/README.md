# Kernel -37, December 27, 2026: slow wake, missed keys, a freeze

Raw logs for `docs/windows-wake-brief-2026-12-27.md`. Daily device tree, on battery.
Addresses, serial numbers, UUIDs, the machine ID and the user name are replaced; `audit`
and NetworkManager lines are left out. Files ending in `.xz`: `xzcat FILE`.

| File | What it holds |
| --- | --- |
| `kernel/fe9fb276-kernel.txt.xz` | the whole kernel log of the boot: 65 practice sleeps, 5 real ones, the freeze |
| `kernel/fe9fb276-freeze.txt` | the last 8 seconds of it |
| `services/fe9fb276-services.txt` | logind, systemd, the lock screen and test markers from 09:49 |
| `tests/suspend-test-20261227T095301.txt` (`.log`) | the five real sleeps, and the per-driver resume times |
| `tests/dsp-stall-*` | 30 practice sleeps, twice |
| `wow/` | wake-over-wireless on (boot `d5f6dfb0`): 31 practice sleeps, 5 real ones, the kernel log |
| `tests/ec-test-*`, `devices-*`, `boot-*` | the EC before and after, devices, boot reports (`d5f6dfb0` is the boot after the freeze) |

**Times in `kernel/`:** in brackets, when the kernel printed the line (it stands still
while asleep); then when the journal received it, which for a sleep is after the wake.

| Symptom | Where |
| --- | --- |
| Slow wake | kernel log, 1132.18 to 1137.04 (keyboard 1), 1150.88 to 1155.73 (2), 1169.59 to 1173.42 (3), 1200.93 to 1203.62 (lid), 1232.03 to 1235.85 (long) |
| Lock screen's password step | services, `Failed to start gdm-authd verification`, first line after each wake |
| Missed keys | not logged: only the press that worked is, as `Triggering wakeup from IRQ 263`. `-36`, two sleeps without a reaction: `captures/2026-12-27-k36-k37/k36-logs/suspend-test-20261226T183237.txt` |
| Lid does nothing | services, 10:12, `Unit suspend.target is masked` |
| Freeze | `fe9fb276-freeze.txt`, last line |
