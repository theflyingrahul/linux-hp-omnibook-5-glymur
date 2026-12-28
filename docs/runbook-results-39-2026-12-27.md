# Kernel -39: first results, December 27, 2026

`7.4.0-glymur-39`, first tests, with the refreshed device trees (`d3edfe25…`), on battery. Runbook:
`docs/linux-runbook-39-2026-12-27.md`. Logs: `captures/2026-12-27-k39/`.

| Step | Result | In short |
| --- | --- | --- |
| `leak` | PASS | 40 rounds each with the microphone and the headphones; `-38` was expected to stall after about 13 |
| `cpu` | PASS | both clusters follow, within about 1 %; the first FAIL was the script's fault |
| `heat` | PASS | hottest 90 C, slows down to 3033 MHz, 53 C 20 s after the end |
| `ssd` | PASS, **needs a kernel change** | the deepest link state works once the SSD may ask for a delay |
| `headset` | **FAIL** | plays, but left and right swap at random; every second recording is empty; plugging is noticed only when the codec wakes |
| `sleep` | recorded | one sleep of 11 h 16 min, 0.41 W, ended by the lid |
| `connected` | PASS | 12 min at 1.41 W, all USB devices back |

No unanswered audio DSP command and no SSD error in this boot, the night included.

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
  `boards/hp-omnibook-5-16-bf1xxx/tmpfiles/`). It held across two restarts.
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

### Looked at again on December 28

With the codec kept awake (`power/control` = `on`), headset in. Log: `headset-2026-12-28.txt`.

- **The tone in the speakers was not a second fault.** The headset plays, with the speakers' stream closed; the
  owner heard it there.
- **The jack:** with the headset in and the codec asleep Linux said "unplugged", until a control was read
  that wakes the codec. That confirms point 1. A plug change while it is kept awake was not tried.
- **Left and right swap at random when a stream starts,** as on `-23`: reversed in 7 of 11 streams. Within one
  stream it seems to stay. The registers of the SoundWire controller, the codec and the RX and TX macros are
  the same in a correct and a reversed stream, but for three that look like counters. So: timing at
  the start, for example the two channels one step apart. The place is not found.
- **The microphone works, but every second recording is empty:** 1, 3, 5 and 7 of 8 equal ones, with `hw_ptr`
  at 0. Period, buffer, access mode and a 6 s pause change nothing. The registers do not differ here either.
  That explains point 3.
    - The built-in microphones recorded through the same front-end driver (one try).
    - First suspect: `backports/0184`, which changed how capture starts. Whether `-38` did the same is not known.
    - Likely not the cause of the swap, which does not alternate.

## Sleep, the night to December 28

On battery, nothing plugged in, sound on, lid closed from 21:53 to 09:09.

| | |
| --- | --- |
| Asleep | 40573 s in one piece, ended by the lid |
| Deepest state | 99.8 % of it, entered 327 times |
| Battery | 34500 to 29860 mWh, **0.412 W** |

- **Before:** 0.63 to 0.72 W on `-36` and `-37`, in sleeps of 8 to 12 minutes. **Windows:** 0.17 to 0.22 W on a good
  night, 0.65 W on average (`docs/power-comparison-2026-12-27.md`). What uses the rest is not known.
- **The SSD's delay was still set by hand,** so its share is in this figure. `-39` alone was not measured.
- **Wi-Fi did not end the sleep,** as it did on `-38`, and was connected again afterwards. `backports/0188`
  was in place; one night does not prove that it is the reason.

**Everything plugged in** (hub, monitor, stick, card reader, receiver, USB sound; no phone): awake 5.57 W,
asleep 715 s at 1.41 W, deepest state 99.7 %. The keyboard woke it.

**Errors:**

- **EC:** at each of the two wake-ups one I2C transfer failed (`geni_i2c a84000.i2c: GPI transfer failed: -5`).
  Its temperatures can be read afterwards. Open, not urgent.
- **microSD card:** read errors and resets from the moment it was plugged in, before the sleep. Probably the
  card that `docs/fedora-card-2026-12-27.md` calls faulty.

## Next

1. **Headset, for the next kernel:** the wake-up interrupt (GPIO 193 first), the empty recordings (compare with
   `-38`, eight times `arecord -D hw:0,5 -f S16_LE -r 48000 -c 2 -d 1`), the left/right swap.
2. **Sleep without the SSD's delay,** if its share matters: after a restart, `sudo bash ~/test-39.sh --again sleep`.
3. **USB-A rail:** tried, on hold: the receiver does not work there at all (`docs/usb-a-receiver-2026-12-28.md`).
4. **Next kernel:** the SSD's delay, the device tree without the boost cut-off, the codec's wake-up once known.

The kernel reported four partitions of the boot stick as not cleanly unmounted. Check it in Windows before
writing to it.
