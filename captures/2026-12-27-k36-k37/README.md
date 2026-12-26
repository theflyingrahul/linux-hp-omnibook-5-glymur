# Kernels -36 and -37, December 26 and 27, 2026: logs for the Windows side

Addresses, serial numbers, UUIDs, the machine ID and the user name are replaced;
`audit` lines are left out. Files ending in `.xz`: `xzcat FILE`.

| Folder | What it holds |
| --- | --- |
| `kernel/` | kernel logs of every `-36` boot since December 26 and the first `-37` boot |
| `services/` | the same boots: PipeWire, WirePlumber, systemd sleep, test markers |
| `k36-logs/` | all test logs of `-36`: panel, video, suspend, DSP stalls, CPU clock, power, `adrenotop` |
| `k37-logs/` | all test logs of `-37`: pins, touchpad, 65 practice sleeps, speakers, EC, devices, CPU clock |
| `amp-silent-k36/` | registers of both amplifiers and the WSA macro, and the mixer, while the speakers were silent on `-36` |
| `cpu-scmi/` | speed requests by fast channel and by message, with the scripts |

Boots: `50085ecc` and `3eb836b1` are the wrapped-key hang, `930e279d` the DSP stall and
freeze, `1da037fd` the long one (about 180 sleeps, silent speakers), `9d870185` is `-37`.

**The pops** were heard in `9d870185` between 00:35:54 and 00:38:43 on December 27
(`k37-logs/dsp-stall-20261227T003548-silence.txt`). They were not recorded.
`speaker-cycle-20261227T003849.txt` played to a dummy output and is not valid.
`dsp-stall-20261227T004535` had Firefox's stream open, not its own.

No audio recording is included. Results: `docs/runbook-results-36-2026-12-26.md` and
`docs/runbook-results-37-2026-12-27.md`. Questions:
`docs/windows-speaker-pop-brief-2026-12-27.md`.
