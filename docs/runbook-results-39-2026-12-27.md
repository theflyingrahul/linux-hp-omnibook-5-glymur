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

- **Installed `-39`:** `/etc/tmpfiles.d/glymur-cpu-boost.conf` enables boost at boot (copy in
  `boards/hp-omnibook-5-16-bf1xxx/tmpfiles/`). It held across two restarts.
- **Next build:** the device tree and `backports/0187` now drop the local 4032 MHz cutoff. The PDP
  driver offers every firmware level, including when booted with an older DTB. The 86 °C passive
  trip, with a 3 °C hysteresis, still limits requests through Linux CPUFreq cooling. The updated
  `check-cpu-boost.sh` measures the current policy without writing a boost setting or a frequency
  limit. Repeat it on the next build to verify a short burst, throttling under load and recovery.
- **Turbo classification:** `-36`'s SCMI policy reported 4454 to 4723 MHz as boost. Generic SCMI
  classifies those OPPs using the firmware's reported sustained frequency. The 4032 MHz cutoff in
  our PDP device tree was a local choice based on the all-core measurement.
  [SCMI performance code](https://github.com/qualcomm-linux/kernel/blob/8f886faff6c7fe4ef52885355ff7c32b779cd61d/drivers/firmware/arm_scmi/perf.c)

### Upstream

- Qualcomm enables CPU DVFS on the Glymur reference board with SCMI Performance over the CPUCP
  mailbox. Keep the PDP driver as a local fallback. It reads the frequency and level pairs from the
  firmware table at runtime. The Windows driver provided the table layout and register protocol,
  which were then checked against the hardware on `-38`.
  [Glymur reference-board series](https://patchew.org/linux/20260122-upstream._5Fv3._5Fglymur._5Fintroduction-v6-0-245f408ed82a%40oss.qualcomm.com/)
- On `-37`, polled `PERF_LEVEL_SET` messages moved cluster 0, while cluster 1 returned success
  without moving. Fast-channel writes moved neither. The December 24 mailbox RFC adds multiple
  transmit windows with one shared receive window. Its Glymur DT change still uses transmit region
  0, and its reported test is a boot on a Glymur QCB. Mahua frequency changes need a separate test.
  [Kernel `-37` measurements](runbook-results-37-2026-12-27.md#cpu-speed-cluster-0-follows-messages-not-the-fast-channel) ·
  [Qualcomm mailbox RFC](https://lore.jethome.com/lkml/20261224-mbox-v1-0-23822f62502a%40oss.qualcomm.com/T/)
- Test raw SCMI Performance messages on each transmit region in separate boots before wiring up
  CPUFreq. Record the domain attributes, level responses and measured cycles on both clusters.
  The pinned `scmi-cpufreq` driver keeps one protocol handle and registers one driver, so describing
  a second SCMI instance alone cannot route policies to both controllers. Report the transport and
  clock measurements upstream before proposing a firmware quirk or a new driver.
  [SCMI CPUFreq code](https://github.com/qualcomm-linux/kernel/blob/8f886faff6c7fe4ef52885355ff7c32b779cd61d/drivers/cpufreq/scmi-cpufreq.c)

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
- The `soundwire@7630000` controller has only its `core` interrupt. A
    separate wake path would have to resume the bus before it can service
    a queued alert. See the follow-up below for the two possible sources.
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

### The wake path and the next test

- **SoundWire alert:** The `-39` trace shows the core IRQ servicing each
    GE 35 event, acknowledging bit 4 in `SDCA_INT1` and toggling the
    mechanical detector for the next edge. This follows the codec's
    cascaded interrupt, which `0189` makes visible for class ID 0 and
    `0152` acknowledges. Qualcomm had already posted a fix that checks
    populated SDCA function metadata for the same class ID 0 case.
    [Trace](../captures/2026-12-27-k39/test-39-codec-trace.txt) ·
    [Qualcomm's cascade patch](https://lore.kernel.org/r/20261128-sdw-sdca-cascade-v1-1-a97540779103@oss.qualcomm.com)
- **In-band wake:** The WCD9378 SDCA driver in the pinned kernel sets
    `simple_clk_stop_capable` and leaves `wake_capable` clear. The
    SoundWire core skips peripheral wake preparation in simple clock
    stop. Qualcomm added the `swr2` wake IRQ to its Glymur CRD for a test.
    The controller armed it, but the interrupt never fired with this
    codec. Adding the controller IRQ alone leaves that problem in place.
    [Qualcomm's test](https://lore.kernel.org/r/20261213-qcom-swr-system-sleep-v4-0-1f94cd0d842d@oss.qualcomm.com)
- **HP's sideband wake:** Decoding `ASCD._CRS` gives an exclusive,
    both-edge, wake-capable input with pull-down at ACPI GPIO index 640.
    HP's table maps that to GPIO 193 and GSIV 842. Linux's Mahua pinctrl
    and PDC tables independently map GPIO 193 through PDC 161 to the same
    GIC SPI 810 (842 with the SPI offset). The other `ASCD` interrupt,
    GSIV 793, is the controller's existing core IRQ. The generic SoundWire
    `wakeup` handler requests a level-high interrupt for the bus data
    line. GPIO 193's both-edge signal needs its own verified handling.
    Its transition on plug and unplug while the bus is stopped is still
    unmeasured. [HP's ACPI evidence](audio-headset-path-2026-10-17.md) ·
    [Mahua pinctrl map](https://github.com/torvalds/linux/blob/master/drivers/pinctrl/qcom/pinctrl-glymur.c) ·
    [Glymur PDC ranges](https://github.com/torvalds/linux/blob/master/arch/arm64/boot/dts/qcom/glymur.dtsi) ·
    [SoundWire wake handler](https://github.com/torvalds/linux/blob/master/drivers/soundwire/qcom.c)
- **Windows clock stop:** Ghidra 12.1.4 on `QCASCD8480.sys` version
    `5145.1341.0.0` (SHA-256 `e08eb700f333…`) shows the TX clock-stop
    routine (RVA `0x28580`) writes SDCA masks `0x5c = 0x10` and
    `0x5e = 0x80`, issues `CLK_STP_NOW` at `0x44`, writes `0x08` at
    `SCP_SYSTEMCTRL` (`0x45`) to enable wake, and enables configured
    peripheral IRQs. The manager interrupt dispatcher (RVA `0x24950`)
    has a distinct wake path that calls the peripheral wake notification
    callback (RVA `0x2ee38`). This shows Windows explicitly arms codec
    wake. The driver analysis has yet to tie that callback to GPIO 193 on
    this board. The binary and listings are kept privately in `.work/`.
    [SoundWire register definitions](https://github.com/qualcomm-linux/kernel/blob/8f886faff6c7fe4ef52885355ff7c32b779cd61d/include/linux/soundwire/sdw_registers.h)

The [runtime PM A/B test](linux-runbook-39-2026-12-27.md#isolate-headset-jack-notifications)
observes ALSA notifications before touching the codec. A permanent runtime
PM hold would need power measurements. On another Glymur laptop a WCD9378
hold kept the audio clocks on and prevented deep sleep in the reported setup.
[Zenbook A14 measurements](https://github.com/omacom/omarchy/discussions/11823)

The stereo swap and empty capture need separate tests. The two named
controller registers that differed in both comparisons are command FIFO
read data (`0x5040`) and status (`0x5050`), so their values do not identify a
changed port configuration. A snapshot taken after a stream starts also
cannot rule out a start-time alignment problem. For capture, compare the
same PCM on `-38` and `-39` with the codec awake and the headset route
confirmed in both, counting DSP read-buffer completions as well as file
size. The `-39` capture-buffer change in `0184` belongs in that comparison.

## Sleep, the night to December 28

On battery, nothing plugged in, sound on, lid closed from 21:53 to 09:09.

| | |
| --- | --- |
| Asleep | 40573 s in one piece, ended by the lid |
| Deepest state | 99.8 % of it, entered 327 times |
| Battery | 34500 to 29860 mWh, **0.412 W** |

- **Before:** 0.63 to 0.72 W on `-36` and `-37`, in sleeps of 8 to 12 minutes. **Windows:** 0.17 to 0.22 W on a good
  night, 0.65 W on average (`docs/power-comparison-2026-12-27.md`). What uses the rest is not known.
- **The SSD's delay was still set by hand,** so its share is in this overnight figure.
- **Wi-Fi did not end the sleep,** as it did on `-38`, and was connected again afterwards. `backports/0188`
  was in place; one night does not prove that it is the reason.

**Everything plugged in** (hub, monitor, stick, card reader, receiver, USB sound; no phone): awake 5.57 W,
asleep 715 s at 1.41 W, deepest state 99.7 %. The keyboard woke it.

**Errors:**

- **EC:** at each of the two wake-ups one I2C transfer failed (`geni_i2c a84000.i2c: GPI transfer failed: -5`).
  Its temperatures can be read afterwards. Open, not urgent.
- **microSD card:** read errors and resets from the moment it was plugged in, before the sleep. Probably the
  card that `docs/fedora-card-2026-12-27.md` calls faulty.

## Follow-up on December 28

The normal `-39` entry with boost enabled reached about 4.74 GHz on one
fast core. At full load it started near 4.05 GHz and the requested speed
dropped after the temperature reached 86 °C. The hottest reading was
89 °C. Single-core boost recovered ten seconds after the load ended.

With the NVMe LTR allowance still at zero, the laptop slept for 797 s
and spent 795 s (99.7%) in the deepest state. It woke on lid open, and
the measured draw during sleep was 0.497 W. The short run limits the
precision of that power figure.

The headset check stopped before insertion or capture. The runner passed
`0` to `alsactl monitor`, which expected an ALSA control device such as
`hw:0`. The runner now passes the hardware control name and records the
monitor error in the main log if startup fails again. Rerun just the
[headset check](linux-runbook-39-2026-12-27.md#run-the-follow-up-checks-from-the-boot-stick).

## Next

1. **Headset:** run the passive runtime PM comparison, then verify GPIO 193
    transitions if it points to the wake path. Compare empty recordings with
    `-38` and check the left/right swap separately.
2. **NVMe suspend power:** repeat longer runs with and without the SSD's
    latency allowance if its effect needs to be measured.
3. **USB-A rail:** tried, on hold: the receiver does not work there at all (`docs/usb-a-receiver-2026-12-28.md`).
4. **Next kernel:** the SSD's delay, the device tree without the boost cut-off,
    and the codec wake path once verified.

The kernel reported four partitions of the boot stick as not cleanly unmounted. Check it in Windows before
writing to it.
