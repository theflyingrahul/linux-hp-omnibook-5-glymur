# Second upstream device tree on linux-next, December 27, 2026

Logs behind `docs/board-v2-results-2026-12-27.md`. Hardware addresses and serial numbers are removed.

| File | Holds |
| --- | --- |
| `board-v2-20261227T202210.txt` | the check with the old pin count (false FAIL) |
| `board-v2-20261227T204255.txt` | the check with the fixed pin count: PASS |
| `board-v2-idle-20261227T205758.txt` | second boot, USB-C ports asleep: the picture question got no answer (FAIL) |
| `board-v2-idle-20261227T205921.txt` | the same again: PASS |
| `boot-20261227T205835-273f3466.txt` | the second boot's report, taken during the first of these runs |
| `board-v2-sleep.txt`, `board-v2-sleep-2.txt` | the two sleeps: 84 s and 175 s |
| `usb-charger-watch.txt` | USB devices, supplies and Wi-Fi state as they changed, polled every 0.5 s |
| `kernel-usb.txt` | the kernel's USB messages during the plugs |
| `wifi-4-minutes.txt` | the ping summary and the download |
