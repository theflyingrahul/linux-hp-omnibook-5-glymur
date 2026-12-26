# Results of -36: a Register Read Hangs, the Encoder Starts, December 26, 2026

`7.4.0-glymur-36`, runbook `docs/linux-runbook-36-2026-12-25.md`. Logs on the
laptop: `/var/log/glymur/test-36-*`, not yet copied to `captures/`.

| Step | Result |
| --- | --- |
| panel | pass: the controller suspended in all three blanks |
| monitor | pass: suspended after unplugging, 0 interrupts in 5 s; errors while unplugging, see below |
| speakers | 10 of 10 tries clean, 2 feedback inputs; the answer about the tone was not recorded as "y" |
| jack | fail: plugging in is detected (mode 3), unplugging is not, the jack stays "off", 2247 alert retries |
| suspend | **4 of 4 sleeps came back on the charger; on battery the audio DSP stopped after practice round 3 and the laptop froze; on battery 5 of 5 came back without audio, and 5 of 5 with audio in a repeat** |
| video | **the H.264 encoder works** (second run, `v4l2-ctl`); decoding still works |
| hwkey | **froze the laptop** |
| ramlog | not decided |
| pins | not run |

## Speaker protection and tuning: where they stand

- **Kernel:** the protection series (`backports/0132`–`0150`) is in `-36` and
  shows on the card: `Speaker Protection Calibrate`, `Calibration State` (0) and
  `T0`, which reads 32 and 33 °C from the amplifiers. Both feedback inputs exist.
- **Not running:** the installed topology has neither protection module nor the
  feedback path, `VISENSE Switch` is off on both amplifiers, and nothing has
  shown yet that the feedback carries data. The volume limits are in place
  (PA 6 = 0 dB, digital 81 = -3 dB) and must stay.
- **Speaker filter:** HP's MSIIR filter as a topology variant exists since
  October 23 and was never tried on the laptop. The installed topology is the
  plain one.
- **Microphones:** raw, with +16 dB of digital gain. HP's noise suppression and
  echo cancellation are not mapped to a topology yet.

## The freeze: `hwkey`

The step started 39 s after boot. The module loaded, and the log ends at "if
this is the last line, reading the registers hung the laptop". The journal ends
at the module load, without a crash record.

Which of the five registers it was is not known, because the output is only
shown after all of them. The kernel's ICE driver had read the version at boot
and reported HWKM v2, so the key manager's own registers (`0x9000`, `0x9004`),
which it does not read in this mode, are the likely ones (inferred). "Clocks on"
in the log is what the module believes, not a measurement.

With the hang of "generate" on `-34` that makes two hangs on the crypto engine
of the UFS block, which this laptop does not use. **Do not run `check-hwkey.sh`
again in any mode.** Hardware-wrapped keys through this engine are closed.

## "suspend HUNG" was wrong

The summary says so, but the laptop shut down cleanly on December 25 after the
refused sleeps. `test-36.sh` took every unfinished step of an earlier boot for a
hang, and saved the log of an unrelated boot with it. It now looks for a clean
shutdown in the boot the step started in, and repeats the step in that case.

## Sleep works on the charger

Second run, 18:32, a fresh boot, headset and USB-C unplugged, battery charging,
boot stick plugged in (`suspend-test-20261226T183237.txt`).

| Sleep | Asleep | CX, AOSS and DDR sleep | Woken by | Wi-Fi back after |
| --- | --- | --- | --- | --- |
| 1 | 41.8 s | 36 s | keyboard | 2 s |
| 2 | 50.1 s | 42 s | touchpad | 2 s |
| 3 | 37.3 s | 32 s | touchpad | 4 s |
| lid closed | 481.4 s | 414 s | lid | 4 s |

- No sleep ended by itself, the three with the lid open included.
- **The keyboard woke it only in the first sleep.** In the second and third it
  did not react, and the owner used the touchpad. The keyboard's interrupt can
  wake the laptop, as the first shows. Two suspects, neither tested: `i2c-hid`
  puts the keyboard to sleep on suspend (the driver has a quirk against that,
  `I2C_HID_QUIRK_NO_SLEEP_ON_SUSPEND`), and the EC enters its own standby.
- The Wi-Fi firmware started at the first try in all nine rounds. So the repair
  for a failed first try (`backports/0130`) was not exercised.
- **The two failures** are the SanDisk boot stick: `error -71` after practice
  rounds 2 and 3. It came back each time. This is the known fault of the stick or
  its port.
- **The open question is the battery.** The freezes on `-21`, `-26`, `-31` and
  `-34` were all on battery; this run was not. Suspend stays masked.
- During the lid sleep the clock ran again briefly about every 42 s, and the SoC
  left its deepest state 187 times. What does it is not known; the battery was
  charging.

## On battery: the audio DSP stopped, and the laptop froze

18:47, the same boot, battery at 89 %, no charger, no boot stick
(`suspend-test-20261226T184734.txt`). It never came to a real sleep.

| Time | Event |
| --- | --- |
| 18:47:36 to 18:48:12 | practice rounds 1 to 3 pass |
| 18:48:13 | about 0.6 s after round 3: "close the audio stream" (`APM_CMD_GRAPH_CLOSE`, `1001004`) goes to the DSP and is never answered |
| 18:48:16 | the first release of an audio clock (`1001010`) is not answered either |
| 18:49:03 | round 4: refused by the headset driver, which needs those clocks (`-16`) |
| 18:49:08 | round 5: stops at `PM: suspend entry`, before programs are frozen |
| 18:50:14 | last message; 26 DSP timeouts by then; switched off |

The times of the commands are the times of the messages minus the 5 s wait.

- **This is the freeze of `-17`** (`docs/runbook-results-17-2026-10-23.md`): the
  same two commands fail first, in the same order. Everything that needs the
  DSP's clocks then blocks, which reaches the keyboard and the display.
- Not known: why the DSP stops. The stream was closed right after a resume, but
  in the rounds before nothing happened.
- **Not shown: that the older freezes at `PM: suspend entry` (`-21`, `-26`,
  `-31`, `-34`) are the same.** Their journals end there and have no DSP
  timeout; messages of a sleep reach the disk only after it. It would fit.
- Nor is it shown that the battery matters: one run on each.
- **RAM log:** empty again, with "uncorrectable error in header", although the
  firmware had been told to keep the RAM. Holding the power button most likely
  cuts the RAM's power, so the log cannot help after such a freeze.

`check-suspend.sh` now ends the test when the DSP stops answering, and
`--no-audio` stops the audio services first. The check finds the stall in this
boot's log and nothing in the run on the charger; the new mode has not run yet.

## On battery without audio: every sleep came back

18:55, a fresh boot, on battery, audio services stopped
(`suspend-test-20261226T185537.txt`). **The first long sleep on battery that
did not freeze** since `-21`. No DSP timeout.

| Sleep | Asleep | Deepest state | Average power | Woken by | Driver resume |
| --- | --- | --- | --- | --- | --- |
| 1 | 49.8 s | 46 s | 1.8 W | keyboard | 2.1 s |
| 2 | 41.4 s | 38 s | 1.4 W | keyboard | 2.1 s |
| 3 | 52.0 s | 48 s | 1.6 W | keyboard | **8.6 s** |
| lid | 197.4 s | 184 s | 0.7 W | lid | 2.1 s |
| 10 minutes, lid | 717.9 s | 670 s | 0.6 W | lid | **8.5 s** |

- This fits audio as the cause of the freeze, but it is one run with audio (froze)
  and one without (passed). The older freezes are still not explained for certain.
- The keyboard worked in all three; on the charger in one of three.
- The script's "FAIL" is the slow Wi-Fi start in the two marked sleeps.

### Why waking is slow

| Part | Time |
| --- | --- |
| PCIe links of Wi-Fi and SSD, one after the other | 0.6 s |
| Wi-Fi firmware loaded again | 0.5 s |
| Wi-Fi driver started again, other drivers beside it | 0.9 s |
| programs running again until GNOME reacts | about 0.3 s |
| **extra, if the Wi-Fi firmware does not start** | **about 6.5 s** |

- Nothing on the screen can change before the drivers are done, so a good wake
  takes about 2.5 s and a bad one about 9 s. Wi-Fi has the largest part in both.
- The failed starts are the fault of `-34` (now 2 of 5 real sleeps in this run, 0
  of 4 on the charger): the boot loader's event does not come.
- **Wi-Fi came back both times,** without the 20 s wait of `-34`. In sleep 3 the
  second start succeeded, the repair as intended (`backports/0130`). In the long
  sleep the second start failed too, this time with an error from the firmware
  (`SYS_ERROR`), and the driver's full reset brought it back at the third.
- **Going on without the event does not help** (`backports/0131`): both times the
  firmware did not start either, and that wait is 5 s. Resetting at once when the
  event is missing would save them.
- The EC's first I2C transfer after a resume fails (`GPI transfer failed: -5`)
  in 9 of the 10 battery sleeps of this boot, with good Wi-Fi starts too. So it
  is not tied to the Wi-Fi fault, as the notes on `-34` had asked.
- That full reset ran while the repair was still going on, and the kernel warned
  four times about an interrupt enabled twice (`__enable_irq`, from
  `ath12k_core_reset`). The two recoveries should not overlap.
- Not measured: the time from the key press to the wake-up interrupt.

## On battery with audio again: all passed

19:19, the same boot, on battery, audio services running
(`suspend-test-20261226T191938.txt`): five practice rounds and five sleeps, all
"pass", the longest 648 s asleep at 0.6 W. No DSP timeout, every Wi-Fi start
good, every wake 2.1 s in the drivers, the keyboard 3 of 3.

- **So the DSP stall is occasional.** With audio on, it came after one of the 22
  practice rounds and sleeps on `-36` on this day. The run without audio proves
  little then: it could have passed by chance.
- The audio session looked the same in the logs of the frozen run and this one.
  What makes the difference is not known.
- The script left suspend enabled, by its rule. One pass does not outweigh a
  freeze an hour earlier; a longer series is needed (below).

## 100 practice rounds: no DSP stall, but Wi-Fi was left off

19:45 to 20:10, on battery, audio services running
(`dsp-stall-20261226T194509-audio.txt`): 100 of 100 rounds, no DSP timeout.

- **This does not clear audio.** The speaker stream was closed at every check,
  before and after each round, and the DSP had died closing a stream. The rounds
  most likely never did that. `check-dsp-stall.sh --silence` keeps a silent
  stream open while the drivers suspend, and closes it right after the resume;
  about 5 s a round instead of 14.
- **With `--silence`, 20:29 to 20:36: 60 of 60 rounds, no stall.** A stream was
  open in every suspend and closed twice a round, in 80 to 90 ms. So closing a
  stream around a resume is not enough. Today's count is one stall in about 180
  practice rounds and sleeps with audio on.
- **Wi-Fi in that run:** the first start failed in 9 of the 60 rounds, and in two
  of them the second as well. Over both loops the first start failed in 13 of 75
  rounds with the interface open and in none of the 85 with it closed. Closing it
  before a suspend may avoid the fault; not tried on purpose yet, and two of ten
  real sleeps on battery failed too, where NetworkManager disconnects first.
- **Wi-Fi firmware, first loop:** the first start failed in 4 of the 100 rounds, all between
  19:46 and 19:49. The second start repaired three. In the fourth it failed too;
  the driver recovered 17 s later, but left the interface closed (`ENETDOWN` on
  every scan) and Wi-Fi stayed off for the rest of the loop, 23 minutes. Turning
  Wi-Fi off and on repaired it at once.
- A practice round bypasses NetworkManager, which opens the interface again after
  a real sleep. That is why the long battery sleep recovered by itself. The loop
  now does the same as `check-suspend.sh` and turns Wi-Fi off and on.
- **iPhone on USB-C afterwards:** on the hinge port the controller started, but
  the phone did not appear for 38 s, and a second try failed after 12 s. On the
  other port it connected in 2 s, and a hub then worked on the hinge port at
  once. No USB controller error, and the phone was unlocked. Whether the rounds
  caused it is open.

## Power and adrenotop

Battery readings on an idle desktop; the reading lags by about 15 s.

| State | Power |
| --- | --- |
| nothing plugged in, brightness 628 of 2047 | **3.1 W** |
| nothing plugged in, brightness 2047 | 6.7 W |
| iPhone and hub (card reader, Dell receiver), brightness 2047 | about 20 W |

The CPU was 0.5 % busy in the second case. The iPhone charges from the laptop,
which most likely is the larger part of the 13 W for the two devices.
`check-power-devices.sh` measures them one by one; not done yet.

`adrenotop`, first run (`check-adrenotop.py`): load, clock, temperature and power
agree with the kernel at rest (208 and 203 mW) and under `glmark2` (82 %,
1700 MHz, 12.5 and 12.4 W). **Memory fails:** the desktop's GPU memory is listed
under `systemd` (process 1) with `gnome-shell` at 0, and the total is about 80 to
100 MiB below the kernel's. Most likely it counts a file handle that both share
once, for the first process it finds. Not run: whether the GPU sleeps beside it,
and ending a process.

## CPU speed: requests are not followed

**Added the same evening:** the top speeds do not come from the suspends; `-34`
showed them in a boot without one (`docs/kernel-37-review-2026-12-26.md`).

After about 180 suspends in one boot (test tree, battery), the clusters ran at
3.08 and 3.45 GHz whatever Linux asked for, 355 MHz included, by the cycle
counter and by a timed loop. `scaling_cur_freq` shows only the request;
`cpuinfo_cur_freq`, read from the firmware, gave 3436800 for cluster 1 too.
The requests do go out (`scmi_fc_call`). Boost, 4454 to 4723 MHz on cluster 1,
is off by default and changed nothing. **Not known: whether a fresh boot does the
same.** `check-cpu-clock.sh` tells in 15 s. Earlier notes of "3.4 to 4.0 GHz"
used the reported value. While this holds, throttling the CPU does nothing.

## Temperature sensors and throttling

- **Sensors:** a load on each of the 12 cores warmed that core's two sensors
  most, 12 of 12; a GPU load warmed the GPU zones by 11 to 16 °C.
- **With emulated temperatures:** EC thermistor 4 at 52 °C lowered the limits of
  both CPU clusters and the GPU by one step within 5 s and released them; a GPU
  zone at 97 °C lowered the GPU's. At 45 °C nothing happened, as intended.
- One step does nothing on cluster 1: the first three steps are the boost
  speeds, which are off.
- A CPU sensor at 106 °C does nothing in Linux. HP throttles there at 105 °C, and
  Linux leaves it to the firmware, which was not tested.
- EC thermistor 2 only has a shutdown limit; Windows lowers the power budget
  at 58 °C.

## Silent speakers

At 20:46 the speakers were silent on this boot. No DSP timeout; stream, mixer and
both amplifiers looked right, and a tone did not reach the microphones. Both
amplifiers had `PA_FSM_ERR_COND0` = `0x08`, whose meaning is not known, and
reopening the stream did not help. Registers: `.work/k36-2026-12-26/`. The owner
thinks there was sound earlier in the day.

## The H.264 encoder works

With the ARP buffer at 409,600 bytes the firmware no longer refuses the start
(`venc_c2Start(3951)` is gone). It went to core 0 ("Core changed from 1 to 0")
and worked through a series of frames. No hang and no SMMU fault. So the reading
in `docs/video-encoder-arp-2026-12-25.md` holds: the buffer was too small.

"No encoded frames" does not say anything about the encoder: `ffmpeg` crashed
(segmentation fault, after a warning about time stamps) before it finished the
file. `check-video.sh` now encodes with `v4l2-ctl`.

**Second run, 18:23, a fresh boot:** exit 0, no firmware error, hang or SMMU
fault, 59 frames that decode. The script's PSNR of 10.3 dB was a fault of the
test: iris pads the buffers to 736 lines, `v4l2-ctl` fills whole buffers from
the file, and the file had 720 lines a frame. So the encoder was given shifted
pictures, and the file was enough for only 58.7 buffers, hence 59 frames.
Compared with what it was really given, the frames looked at are right: 43 to
62 dB in brightness. `check-video.sh` now pads the input; that has not run yet.

More tests the same day, HEVC and 4K among them, and the reason for `ffmpeg`'s
crash: `docs/video-encoder-works-2026-12-26.md`.

## Smaller points

- **Unplugging the monitor** logged a failed DisplayPort prepare (`-107`),
  vblank and frame-done timeouts for about 0.4 s. The step does not check for
  these.
- **RAM log:** nothing was left after a clean restart nor after this freeze.
  `--keep-ram` only took effect in the suspend step, which did not run on
  December 26, so the firmware was free to clear the RAM. `test-36.sh` now also
  applies it to the `ramlog` restart.

## Next

1. The DSP stall is too rare to wait for in loops. Make it harmless instead:
   after the first command without an answer, `q6prm` should refuse further clock
   requests at once, not after 5 s each with the clock lock held. That loses
   the sound but not the desktop. In
   `-37` as `upstream/qcom-next/0017`.
2. Wi-Fi closed before the suspend: `sudo bash ~/check-dsp-stall.sh 30 --wifi-off`
   (about 4 minutes) counts the failed first starts; 13 of 75 without it.
3. "Ubuntu on SSD": `sudo bash ~/test-36.sh --again ramlog --keep-ram`
4. "Ubuntu on SSD: pin test".

For the next kernel: the larger ARP buffer (`upstream/qcom-next/0018`), the
headset alert, and an error in the headset driver must not refuse a sleep; reset
the Wi-Fi chip at once when the boot loader's event is missing; the Wi-Fi start
outside the resume, or the chip kept running as Windows does.
