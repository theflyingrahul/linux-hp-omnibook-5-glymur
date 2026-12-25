# Windows' Wi-Fi Driver, the EC's Firmware and the Lid, December 25, 2026

Four questions put to HP's and Qualcomm's own code, read with Ghidra: how
Windows wakes the Wi-Fi chip, how the keyboard backlight level is set, how
Windows sleeps, and what the crypto block is doing. Everything here was read,
nothing was run on the laptop. The decompiled code stays private (`.work/`).

New and useful beyond these questions: **the EC's firmware is in HP's BIOS
file**, unencrypted and with its debug messages (`NB7539CEC28WW.bin`, 85 KB,
version 24.28, chip NPCE68Ax, a CompactRISC CR16C core that Ghidra reads;
load address `0x20000`). It answers questions that until now took a test each.

## 1. Wi-Fi: Windows never restarts the chip in sleep

- **In sleep, Windows keeps the chip's firmware running** (MHI state M3, wake on
  wireless on). Linux switches the firmware off and loads it again at every
  resume, and that load is what failed on 2 of 7 resumes on `-34`. Linux does as
  Windows does only when wake on wireless is set up (`iw phy phy0 wowlan enable
  ...`). Not tried here. Open: whether the chip survives, because Linux resets
  the PCIe link in sleep, and whether it then wakes the laptop too often, as its
  wake line did on `-26`.
- **When Windows does load the firmware,** it waits for the same event as Linux
  ("second boot loader runs"), about 15 s, and has no better way of noticing it.
  Linux's design is not wrong.
- **What Windows does better is the failure:** it reads the status and logs of
  both boot loaders from the chip's memory. The addresses are in the patch.

On the failed resumes the chip's own register said that the second boot loader
was running, but the event never reached Linux. Whether the event was lost or
the loader was stuck is not known.

`backports/0131` (ours, not posted, for `-36`) does two things in resume. If the
event is a second late and the register says the loader runs, it goes on without
it. If the firmware still does not start, it logs what Windows would log. A late
event then does not start the download twice. Compiled without warnings; not
booted.

## 2. Keyboard backlight: only "full" can be set

`docs/keyboard-backlight-2026-10-23.md` stands: only F5 steps through the
levels, inside the EC. Now the reason is known. The level is one byte in the EC
(2, 1, 0, then 2 again, at 100 %, 50 % and 0 %), and the command for the
backlight (`0x05`) takes these values and no others:

| Value | Effect |
| --- | --- |
| `0`, `1`, `2` | time-out: 30 s, 3 min, always on |
| `5` | **level 2 at once**; HP's ACPI never uses it |
| `6` | reads the brightness in percent |
| `7` | remembers the level, time-out 30 s |
| `8`, `9` | time-out 3 min (restarted now), always on |
| `0xfe`, `0xff` | read the time-out, read the level |

No other command reaches that byte. HP's event utility only draws the message on
the screen. The keyboard's own vendor channel (HID reports `0x0a`, `0x0b`) only
copies bytes in and out of a buffer; nothing about the backlight was found there.
A slider in Linux would work in one position of three, so the driver stays as it
is.

## 3. The EC in sleep

The EC has its own system state: on, modern standby, off. It enters standby only
when the host sets flag 2 of command `0x01`, and leaves it when the host clears
the flag. **Our driver does this correctly.** The flag command is `n` to clear
flag n, `0x80 + n` to set it, `0x40 + n` to read it.

On battery, ten of its slow ticks after entering standby (about 10 s, judging by
the 30 and 180 ticks of the 30 s and 3 min time-outs), the EC stops most of its
own work until something wakes it. That explains why the first transfer after a
resume can fail; the driver already repeats it.

Two things in our EC driver are wrong or useless, and should be corrected before
v3 is sent:

- **The event line is not held until the event is cleared.** The EC pulls it low
  for a moment (a delay count of 50, probably microseconds) and repeats that
  every ten fast ticks until the host clears the event register. So a missed
  event does not block later ones, as two comments in the driver say. The code
  itself does no harm.
- **Register `0x23` does not exist in this EC.** HP's ACPI writes it, and so do
  we; the EC ignores registers that are not in its table.

## 4. The lid: a difference that may be the self-wake

On `-26`, `-31` and `-33` every sleep with the lid open ended by itself after 1
to 2 s, on the lid line (`docs/suspend-review-2026-12-25.md`).

- **It is not the EC.** It changes its lid output only when the lid has really
  moved, and its deeper sleep comes later than the wake-ups.
- **The wiring in Linux is right:** HP's lid interrupt is the same line (4147,
  Linux's SPI 4115, PDC pin 182).
- **The trigger differs.** HP declares both edges, able to wake. Linux changes
  the line to "lid opened" only when it goes to sleep, because our device tree
  has `wakeup-event-action`. With the lid open that is the state the line is
  already in.

The test device tree for `-36` drops that property, so the line stays as HP has
it. The rest of both device trees is unchanged (compared after compiling). If
the self-wakes stop, that was the cause. The price: closing the lid of a sleeping
laptop wakes it for a moment. Windows may also just ignore a false edge, and then
this will not help.

## 5. Windows' sleep states are ours

HP's ACPI gives Windows core state `0x4`, cluster state `0x50` and system state
`0xC300`. Together that is `0x0200c354`, exactly what Linux asks for. A wrong
sleep state is therefore not the cause of the freeze on battery.

The interrupt controller for sleep (PDC) has two modes, and Windows' GPIO driver
handles the one in which it latches interrupts. Linux assumes the other one for
this chip without checking. The interrupt counts of `-34` (25,757 for the
touchpad, 3 for the EC, neither stuck nor flooding) say that Linux is right.

Not done: the power manager's own code (`qcpep8480.sys`). Only its messages and
HP's tables were read. Without knowing where the freeze happens there is nothing
to look for; the kernel log in RAM of `-35` should show it.

## 6. Wrapped keys: look before calling

`check-hwkey.sh status` is new. It reads the key manager's status register, the
one Linux's own driver reads, and makes no key and no firmware call. If the
manager never finished starting, "generate" cannot work and the hang is
explained. Reading could hang the laptop as well, though that is unlikely. Built
for `-34` and `-35`, not run.

## The EC's commands

For the driver, from the firmware's own tables. Registers are read over I2C
directly; commands go through the mailbox (`0xed`, `0xee`, `0xef`).

| Command | Meaning | Used by our driver |
| --- | --- | --- |
| `0x01`, `0x03`, `0x06` | flags; in `0x06`, 8 and 9 are the mute LEDs | `0x01`, `0x06` |
| `0x04`, `0x07`, `0x08`, `0x09` | single settings; meaning not worked out | no |
| `0x05` | keyboard backlight, above | yes |
| `0x0a` | lid, power supply and battery present | no |
| `0x0c`, `0x0e` | an output pin; two stored bytes | no |
| `0x26` | temperature sensors 0 to 10 | yes |
| `0x27` | writes one of 8 bytes for the thermal control | no |
| `0x28` | thresholds of a sensor, read and write | no |
| `0xba` | battery data | no |
| `0xbb` | battery and charging mode | no |
| `0xbc` | fan: `1` a flag of the thermal control, `2` percent, `3` speed, `4` a second speed value; `0x20`–`0x25` replace a sensor's value; `0x26`, `0x27` replace fan control's input or speed | `3` |
| `0xbd` | Fn lock and others | `1` |

The `0xbc` values from `0x20` up and `0x27`, `0x28` change how the laptop cools
itself. Do not write them without a plan: a wrong value can stop the fan.
