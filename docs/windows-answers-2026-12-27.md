# Answers from the Windows Side: Waking, CPU Speed, Speaker Pops, December 27, 2026

Answers to `docs/windows-wake-brief-2026-12-27.md` and
`docs/windows-speaker-pop-brief-2026-12-27.md`, from HP's and Qualcomm's drivers, the EC's
firmware and the `-37` logs. **Read, not run:** nothing here has been tried on the laptop.
Decompiled code stays in `.work/`.

## Decisions on the proposals

| # | Decision | Why |
| --- | --- | --- |
| A, Wi-Fi asleep with its firmware up | **take** | Windows does exactly this. The self-wakes must be fixed first, below |
| B, `0010`, no sleep during a recovery | **take** | right in any case; firmware can crash at any time |
| C, `0011`, start the firmware later | **drop** | not reached with A |
| D, `0009`, keyboard left on | **drop** | it cannot help, below |
| Video, `0006` and `0008` | **take** | `0008` with one addition: if the late drain cannot be sent, waiting programs are told |
| Video, `0007`, restart the firmware | **replaced** | Dmitry Baryshkov posted the same, plus the fix for a deadlock that the restart runs into (patchwork series of 2026-12-18) |

What was taken is in `patches/kernel/backports/0164` to `0181`; `docs/kernel-38-review-2026-12-27.md`.

## The keyboard: in standby the EC only takes a held key

While the laptop sleeps, the EC scans the keyboard in a different way than when it is on
(`FUN_0003363e`, `FUN_00033a28`). A key counts only after it has been down for 100 scans in
a row, and the scans are about 1 ms apart: **about a tenth of a second or more.** A quick
tap is dropped without a trace, and so is the next one, however many there are. That fits
the owner's report: several presses are needed until one happens to last long enough.

- It is the same on battery and on the charger.
- `SET_POWER(SLEEP)` is innocent: once the EC takes a key, it pulls the interrupt line low
  and holds it, also in that state. That is why `0009` cannot help.
- **Test:** press one key once and hold it for half a second. This should wake the laptop
  every time. Windows should behave the same, because the EC decides alone. Not checked.
- There is no setting for the 100 scans outside the EC. Linux could only avoid them by not
  telling the EC about the standby, which costs power and changes the power LED. Not done.

An earlier version of this note said that the first press only wakes the EC. That code
belongs to the state in which the laptop is off, not asleep.

## Standby power: Linux never tells the charger firmware

| | Windows | Linux, `-36` and `-37` |
| --- | --- | --- |
| battery, asleep | 0.17 to 0.25 W in good periods | about 0.6 W |
| time in the SoC's lowest state | 99.6 to 99.8 % | 93.4 % on battery, 86.2 % while charging |

- In every Linux log the SoC leaves that state for 0.33 s **every 5.0 s on battery and
  every 2.5 s while charging**, with the CPUs, the audio DSP and the compute DSP asleep.
- Windows' driver for the charger firmware (`qcpmicglink8480.sys`, sha256 `2c716109…`) writes
  **2 to address `0x30150` when standby begins and 1 when it ends**. Linux writes nothing.
- Qualcomm posted a Linux driver for this register space on December 25 (patchwork 15125878
  and 15125881). It calls the address `GIO_SVC_SYS_SET_POWER_STATE` and does not write it.
- `-38` carries that driver and one patch of ours that writes the two values.
- Four of Windows' own sleeps were bad too (0.72 to 1.06 W); there the lowest state was
  never reached.
- **Not proven:** that this register stops the 5 s rhythm, and that 0.6 W then becomes
  0.2 W. All Linux figures also had the USB stick plugged in, which costs something.

## Wi-Fi

- **Windows, going to sleep:** waits for all data and management frames to be sent, sets
  the wake reasons the system asks for, turns wake-over-wireless on, waits for the
  firmware's answer, checks again that nothing is pending, waits a little longer, then puts
  MHI into M3. Linux has all of it except the second check and the extra wait.
- Windows logs the reason of every wake. Linux has the same message, but our kernel is
  built without `CONFIG_ATH12K_DEBUG`. The wake reasons of `-37` are therefore unknown.
- **One cause of a self-wake is found:** at 1500 s a scan was running. `ath12k` stops the
  scan, but tells mac80211 from a work item that cannot run before the sleep. The warning
  "resume with hardware scan still in progress" is this. The driver should flush
  `scan.vdev_clean_wk` when a scan is cancelled.
- The other two self-wakes (0.3 s and 11 minutes) need the reason from a new log.
- **The firmware start:** in 25 of 100 starts the "second boot loader runs" event is missing.
  It normally comes 0.05 ms after the change to M0. Nothing new on the cause.
- Three of the starts crashed instead, all about 0.45 s after the chip was ready.
- Two oopses during a recovery were fixed upstream this week (patchwork 15127760, 15128497):
  taken. 15110932 to 15110935, a rework of the reset, are large and unreviewed: not taken.

**The wake is faster than measured.** `check-suspend.sh` lets the kernel print every
driver's times, and printing them takes 0.47 s before programs run (0.003 s without). That
is the "about 0.5 s, not explained". The next largest part is the two PCIe links, 0.3 s
each, one after the other.

## CPU speed: Windows does not use SCMI's fast channel

From `qcpep8480.sys` (the one Windows runs):

- There is **one controller and one mailbox per cluster**: `pdp0` sends at `0x19980000`,
  `pdp1` at `0x1a980000`; both answer at `0x17610000`. Linux knows only `pdp0`. That fits
  cluster 1 answering "success" and doing nothing: the request goes to the wrong controller.
- The address Linux takes for the fast channel, `0x19980118`, is mailbox channel 3 there.
  Windows calls it `pcc_core0`; channels 3 to 8 are one per core.
- Windows sets the speed through **one register per core**, holding the wanted, the lowest
  and the highest level. Its address, and the table of levels, come from a table that
  the firmware leaves at `0x81e00000` (laid out like ACPI's PCCT: header `0x30`, `0x3e`
  bytes per core; levels at `0x48c`, `0xd8` bytes per cluster).
- On this laptop Windows idles both clusters at 355 MHz, so it works for both.

Qualcomm posted support for several send areas in the mailbox driver on December 24
(patchwork 15124562 to 15124565, RFC), booted on a Glymur board. It confirms the layout.
No report of measured speeds on Glymur or Mahua was found.

**Next:** `check-pdp-table.py` reads the table through `/dev/mem`, and with `--try` asks each
cluster for three speeds through these registers, measures them and puts them back. It works
on `-37`; not run yet. Then choose: a second SCMI instance for `pdp1` plus messages instead of the
fast channel, or the per-core registers as on Windows.

## Speaker pops: start and stop compared

From `qcaucd8480.sys` (sha256 `4e87db22…`), around `0x140062640` and `0x140062764`; not
every branch was followed.

| Step | Windows | Linux |
| --- | --- | --- |
| before start | class-H control `0x67`; `PWRSTG_DBG` `0x08`, `PDRV_HS_CTL` `0x52` | class-H always `0x67`, the rest at reset values |
| start | `PA_FSM_EN` = 1 | gain from register on, `PA_FSM_EN` = 1 |
| right after | `PWRSTG_DBG` = `0x0c`, `PDRV_HS_CTL` = `0x5a` | **missing** |
| stop | **`PA_FSM_EN` = 0 first**, class-H off; the gain is not touched | **gain from register off first**, then `PA_FSM_EN` = 0 |
| gain | left to the compander (`CSR_GAIN_EN` = 0) | from the register, although the compander port is on |
| `DRE_IDLE_DET_CTL` | `0x0f` | `0x2f` |

**Main suspect:** the stop. Linux switches the source of the gain while the amplifier
still plays, so the gain can jump. It would be loudest at full volume, as the owner heard.

**For `-38`:** Windows' order at the stop, and the two writes after the start. **Not** the
compander gain: it would lift the volume cap, and belongs with speaker protection. No wait
for the amplifier to settle was found in the part that was read.

The only register that differed while the speakers were silent on `-36` is an interrupt
status (`INTR_STATUS0`, `0x40` against `0x60`, both amplifiers). It explains nothing.

## Still open from `-37`

- The `headset` step was not run; the unplug fault cannot be fixed without its trace.
- The EC driver passed after real sleeps on battery. The first transfer failed and was
  repeated, as designed. For v3 only the rebase on 7.5-rc1 is left.

## Sound over HDMI

It could not work on `-34` to `-37`: the change list of `docs/displayport-audio-2026-12-25.md`
was never carried out here. It is in `-38` (device tree, topology, sound profile).
