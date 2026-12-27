# Kernel -39: first results, December 27, 2026

`7.4.0-glymur-39`, first tests, with the refreshed device trees (`d3edfe25…`), on battery. Runbook:
`docs/linux-runbook-39-2026-12-27.md`. Logs: `captures/2026-12-27-k39/`.

| Step | Result | In short |
| --- | --- | --- |
| `leak` | PASS | 40 rounds each with the microphone and the headphones; `-38` was expected to stall after about 13 |
| `cpu` | PASS | both clusters follow, within about 1 %; the first FAIL was the script's fault |
| `heat` | PASS | hottest 90 C, slows down to 3033 MHz, 53 C 20 s after the end |
| `ssd` | PASS, **needs a kernel change** | the deepest link state works once the SSD may ask for a delay |
| `headset` | **FAIL** | plugging is noticed only while the codec is awake; tone in the speakers; empty recording |
| `sleep`, `connected` | open | |

No unanswered audio DSP command and no SSD error in this boot so far.

## CPU speed

- **The first FAIL was wrong.** `check-cpu-clock.sh` asked for 902400 and 2073600 kHz. The driver's
  levels are 902000 and 2073000, so Linux took the next ones up (1056, 1132, 2227 MHz), and the
  measured speeds match those. The script now picks real levels.
- **The script also left a limit behind.** It wrote `scaling_max_freq` back at the end. Linux takes
  that as a limit set by the user, which boost cannot pass. Fixed.

### Boost belongs on

The owner's point, and the measurement agrees: boost is for short bursts; long loads are the heat
limit's job. MHz of core 6, `check-cpu-boost.sh`:

| Busy fast cores | Limit 4032 | Limit 4723 |
| --- | --- | --- |
| 1 | 4049 | **4638** |
| 2 | 4049 | **4504** |
| 3 | 4051 | **4403** |
| 4 | 4050 | 4051 |
| 6 | 4051 | 4057 |

All 12 cores for 45 s with boost: hottest 90 C, as without. One core reached 4571 MHz again 10 s later.

- **This laptop, now:** `/etc/tmpfiles.d/glymur-cpu-boost.conf` turns boost on at every start (copy in
  `boards/hp-omnibook-5-16-bf1xxx/tmpfiles/`). Not yet tried across a restart.
- **Next kernel:** `qcom,boost-above-khz` is out of the device tree, so every level is a normal one.
  Not compiled yet. The property can go from `backports/0187` too, and the file above is then not needed.
- **Where 4032 came from:** set by us in the device tree. But on `-36`, SCMI also had 4454 to 4723 MHz as
  boost, and Linux takes that line from the firmware's sustained frequency. So it probably is the firmware's.

### Upstream

- **The cut-off:** hard to defend, and no longer needed.
- **The driver:** not expected to be accepted as it is. Qualcomm's own Glymur patches use SCMI
  (<https://lkml.iu.edu/2509.3/01905.html>), and what we know of the table comes from the Windows driver on
  one laptop. Keep it as our patch.
- **Better first step:** report to Qualcomm's developers that SCMI answers "success" and the speed stays.
  Lead: Windows has one controller per cluster, Linux knows only `pdp0`. That does not explain why
  cluster 0 ignores SCMI too. Qualcomm's mailbox series of December 24 (`docs/windows-answers-2026-12-27.md`)
  may be part of the answer; try it on a later kernel.

## The SSD's deepest link state

The suspicion was right: the longest delay the SSD may ask for (LTR capability, both values) is 0.

| Register | L1.2 entered in 25 s |
| --- | --- |
| `00000000`, as started | 0 times |
| `10031003`, 3 ms each | 8 times |

Reading 512 MB afterwards worked (479 MB/s), without an error. **To do:** set it in the kernel. By hand it
lasts until the next restart. What it saves is not measured.

## The headset

Two rounds, the same both times.

**1. Plugging is not noticed while the codec sleeps.** The bus goes to sleep 3 s after its last use. After each
of the four plug changes, the script's first reading still had the old state; the event came
only when the script then read the codec's registers, which wakes it.

- `backports/0189` does its part: each event is handled once, with the right mode (3 plugged in, 0
  out), and there are no alert retries (`-38`: 13 a second).
- **Likely cause:** `soundwire@7630000` has only its `core` interrupt. On SM8750 and Kaanapali the same
  controller also has `wakeup`, and the driver uses it to wake the bus. The numbers differ: SPI 785 on SM8750,
  PDC 40 on Kaanapali. **Glymur's is not known; do not guess it.**
- **Candidate from HP:** the codec's `GpioInt` on GPIO 193 (PDC 640), which our device tree leaves out.
- Not proven yet: that the events come by themselves while the codec is kept awake.

**2. The tone came from the speakers.** The jack was noticed only 0.4 s before the tone, so PipeWire
probably still counted the headphones as missing. The headphone stream did open, so a second fault is possible.

**3. The recording is empty:** a header and no samples. The headset's capture stream was set up. Cause unknown.

`docs/headset-2026-11-21.md` has the headset playing and recording on `-23`.

## Next

1. **Headset, codec kept awake.** As root, until the next restart:

       for d in /sys/bus/soundwire/devices/sdw:3:0:0217:0110:00:3 \
                /sys/bus/platform/devices/7630000.soundwire; do echo on > $d/power/control; done

   Plug in; `GE 35 Detected Mode` must change by itself (`amixer -D hw:0 contents`). Then a quiet tone
   and a 4 s recording. Write `auto` back before any sleep test. Tried once, without a plug change, and
   put back to `auto`.
2. **`sleep`, `connected`:** `sudo bash ~/test-39.sh` goes on there. The stick must be out for `sleep`. In this boot
   the SSD's setting is still on; after a restart it is not. Note which when comparing the power with `-38`.
3. **USB-A rail:** `docs/linux-runbook-usb-a-rail-2026-12-27.md`, last, as it needs a restart.
4. **Next kernel:** the SSD's delay, the device tree without the boost cut-off, the codec's wake-up once known.

The kernel reported four partitions of the boot stick as not cleanly unmounted. Check it in Windows before
writing to it.
