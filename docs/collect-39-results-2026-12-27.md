# What Linux collected for -39, first half, December 27, 2026

Kernel `-38`, boot `d7d78cf3`, on battery, nothing on USB. Runbook:
`docs/linux-runbook-39-prep-2026-12-27.md`. Logs: `captures/2026-12-27-k38/collect-39/`.

| Step | State | In short |
| --- | --- | --- |
| `dump` | done | the dump is there; the journal has lost the log of the stall, a copy had it |
| `power` | done | idle 2.9 W, full load 33.9 W |
| `votes` | done | the highest request among the busy cores counts, and only the first of the three fields |
| `load` | done | 91 C and 38 W at 3.1/4.06 GHz; the fast cluster did not go above 4.06 GHz |
| `eyes` | not run again | the owner had already seen Night Light work on `-38` |
| `dsp` | done | 420 rounds in 10 minutes, no stall |
| `sleep`, `connected`, `pack` | open | the long sleep is planned for tonight |

## CPU speed: which core decides (`votes`)

One core of each cluster asks for something else than the other five. MHz, measured with `perf`
while the core works:

| Request | Cluster 0: that core / another / another while that core works | Cluster 1 |
| --- | --- | --- |
| all lowest (355), one middle (2073; 2841) | 2095 / 624 / 2089 | 2863 / 477 / 2865 |
| all middle, one lowest | 471 / 2094 / 2094 | 1184 / 2863 / 2865 |

- **A cluster runs at the highest request among its cores that are working.** An idle core's request
  does not count: with only the other core at work the speed stays near the low level. The values
  between (471 to 1184) are most likely the half second in which other cores woke up now and then.
- **For the driver:** one policy per cluster; write the same value to all six registers. A request
  left behind in one core's register pulls the whole cluster up as soon as that core works.

The register has three fields of 8 bits. `check-pdp-table.py` takes them as wanted, lowest, highest:

| First / second / third field | Cluster 0 | Cluster 1 |
| --- | --- | --- |
| low / middle / high | 368 to 370 | 366 |
| high / low / middle | 3448 to 3454 | 4518 to 4718 |
| middle / low / high | 2088 to 2095 | 2855 to 2864 |

**Only the first field had an effect.** A "lowest" above it did not raise the speed, a "highest"
below it did not lower it. So the other two either are not limits, or the firmware ignores them when
they contradict the first. Linux must limit the speed itself, by what it writes.

## CPU speed: all cores busy (`load`)

Two readings a level, about 2 s each. Clusters 0 / 1:

| Asked, MHz | Measured | Hottest CPU sensor | Battery |
| --- | --- | --- | --- |
| 1939 / 2841 | 1951 / 2880 | 52 C | 6.2 W |
| 2073 / 3033 | 2090 / 3057 | 57 C | 10.7 W |
| 2227 / 3225 | 2241 / 3251 | 61 C | 14.6 W |
| 2342 / 3436 | 2352 / 3464 | 66 C | 19.4 W |
| 2496 / 3628 | 2515 / 3650 | 73 C | 23.1 W |
| 2630 / 3801 | 2646 / 3824 | 78 C | 25.1 W |
| 2764 / 3955 | 2787 / 3986 | 84 C | 30.9 W |
| 2918 / 4032 | 2935 / 4056 | 89 C | 36.0 W |
| 3072 / **4454** | 3090 / **4056** | 91 C | 38.0 W |

(second reading of each level; the last level has only one). The test stopped at its limit of 90 C.

- **Up to 4032 MHz every level is reached. 4454 is not: it stays at 4056.** With one or two cores
  of the cluster busy, 4518 to 4718 MHz were measured minutes before. So something limits the fast
  cluster when all its cores work.
- **What limits it is open:** a fixed limit for six busy cores, the temperature, or the current. One
  reading at 91 C cannot tell them apart. Asking for 4454 straight away on a cool laptop would.
- **Do not count on the firmware for heat:** it let the sensor go from 51 to 91 C in about half a
  minute, still rising, and did not lower the speed. Whether it steps in above 91 C is not known.
  The driver needs a cooling device before it offers the levels above today's 3.1/3.45 GHz.
- The battery figure lags by several seconds, so the watts of a level belong partly to the one before.
- Afterwards both clusters were back at 3095 and 3466 MHz.

## Power on battery (`power`)

The DSP was alive this time. In brackets the run at 14:35 with the DSP dead.

| State | Battery | Sensor `sys` | Wi-Fi's sensor |
| --- | --- | --- | --- |
| idle, darkest | **2.93 W** (3.51) | 2.83 W | 1.19 W |
| idle, Wi-Fi off | **1.87 W** (1.87) | 2.24 W | 0.80 W |
| idle, brightest | 2.23 W (2.44) | 2.63 W | 1.19 W |
| full load, 12 threads, 3.1/3.4 GHz | **33.9 W** (34.4) | 40.3 W | 1.17 W |

- **The brightest screen again takes less than the darkest,** which cannot be. The battery's reading
  still falls during the first phase, so "darkest" is too high or "brightest" too low. For Windows'
  comparison take the order into account, or wait a minute before the first phase.
- **Wi-Fi costs 0.4 to 1 W when idle,** by its own sensor and by the battery.
- Under load `sys` shows more than the battery gives; the two are not on the same scale.
- `idle` right afterwards: the chip as a whole was asleep for 42 of 50 s (84 %), 554 interrupts a
  second, `sys` 3.23 W. **Its battery figure of 14.42 W is wrong:** the gauge still held the full
  load just before. `collect-39.sh` should wait between the two.
- The SSD's link still never entered L1.2 (90 times L1, 85 times L1.1); Wi-Fi's did, 3856 times.
  The same as on the runs before.

## The audio DSP

**No stall in 420 rounds.** Each round opens, starts, stops and closes the headphone stream and then the
microphone stream, 0.2 s of silence each, with pauses of 40 to 349 ms, for 10 minutes. The speakers were
not used and PipeWire was stopped.

The recorder's last 206 s show what a healthy DSP does (`dsp-messages-summary.txt`, in ms from the
kernel's send function to the callback with the answer):

| Command | Answers | Median | 99 % within | Longest |
| --- | --- | --- | --- | --- |
| open | 566 | 1.05 | 1.31 | 1.99 |
| settings | 2693 | 0.77 | 5.05 | 5.47 |
| prepare | 567 | 0.89 | 4.96 | 5.45 |
| start | 568 | 1.75 | 5.09 | 6.08 |
| stop | 568 | 1.59 | 5.48 | 6.40 |
| close | 568 | 2.61 | 4.94 | 5.25 |

- **Every command was answered, none with an error, within 6.4 ms.** Linux gives up after 5 s, so a stall
  is not a slow DSP, and a time-out of far less than 5 s would be enough to notice one.
- **The transport confirms each packet:** 6666 sent, 6667 reported as taken (`rx_done`; one is from before the
  window). So in the next stall a missing `rx_done` for the last command will mean something.
- **What it does not show:** that the stall needs the speakers. It is rare (three on record), and this
  loop differs from them: no speaker stream, no PipeWire, no sleep. PipeWire ran in all three; two
  came at a close in a practice sleep, one at a start of the speakers' stream without a sleep.
- The recorder stays on until the next restart. That is the best chance now: everyday use, with the
  speakers. A loop on the speakers is ruled out because of the pops.

### The log of the stall is here now

The journal of boot `41b476ff` ends at 17.5 s, most likely lost in the reset at the end of that boot.
A copy taken at 920 s while the DSP was dead has all of it: `41b476ff-journal-to-920s.txt.xz`.
It has 27 time-outs, 25 of the graph manager and 2 of the clock manager. The first is
`GRAPH_START` at 639.49 s, sent about 5 s earlier. The same command then failed every 5 s for as long as
PipeWire tried. The clock manager was first asked, and first failed, at 661.75 s, so when it
stopped answering is not known: at the same moment, or any time up to then.

## The script

`collect-39.sh` had faults that would have given wrong results; fixed here:

| Fault | Effect |
| --- | --- |
| the recorder's watcher stopped at once: a systemd unit has no `SUDO_USER` | a stall would not have been saved |
| `amixer -c 0` does not find controls by name on this card, `-D hw:0` does | the streams' routes were not set |
| `aplay` and `arecord` hang when a signal ends them; `timeout` killed them after 8 s | few and unclean rounds; now they get a fixed length |
| streams that do not run at all were reported as "no stall" | a false result; now it stops |
| Ctrl+C in a step left the sound off and debug settings on (happened) | now undone on exit; not tested with a real Ctrl+C |

New: `--only STEP` runs one step.

## Next

1. If the sound dies in everyday use: `collect-39.sh --again dsp` before any restart.
2. Tonight, on Linux: the long sleep. Then `connected` and `pack`.
3. For the CPU driver: 4454 MHz with all cores from a cool start, and the same with 2, 3 and 4 busy cores,
   to find what limits the speed.
