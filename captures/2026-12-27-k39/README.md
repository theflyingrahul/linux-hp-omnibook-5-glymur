# Kernel -39, first tests, December 27, 2026

Logs behind `docs/runbook-results-39-2026-12-27.md`. Hardware addresses and serial numbers are removed.

| File | Holds |
| --- | --- |
| `test-39-summary.txt` | the results of `test-39.sh`, step by step |
| `test-39-leak.txt`, `-cpu`, `-heat`, `-ssd`, `-headset` | the output of each step; `-cpu` is the second run |
| `test-39-codec-*.txt` | the headset codec's bus registers at each plug change, and the register accesses between |
| `headset-2026-12-28.txt` | the headset again: jack, recordings, left and right |
| `usb-a-rail-20261228T094211.txt` | the LDO7_B test, ended in step 1 (`docs/usb-a-receiver-2026-12-28.md`) |
| `usb-a-rail-kernel.txt`, `usb-a-normal-kernel.txt`, `usb-a-k38-kernel.txt` | the kernel's USB messages: test tree, normal tree, and `-38` for comparison |
| `cpu-clock-wrong-levels.txt`, `cpu-clock-fixed.txt` | the CPU speed check before and after its fix |
| `cpu-boost.txt` | the boost speeds and the full load with them |
| `test-39-sleep.txt`, `test-39-connected.txt` | the night, and the sleep with everything plugged in |
| `kernel-log.txt` | the kernel's messages of this boot until 21:50 |
| `kernel-log-night.txt` | from 21:52 to the next morning, without Wi-Fi's |
| `boot-20261227T213415-f2d3d99c.txt` | the boot report |
