# Does every device sleep deeply and wake up again? December 27, 2026

From the logs of `-34` to `-37`, the `-38` source and HP's ACPI. No new measurement.

## Asleep

The best evidence is the chip itself. It reaches its lowest state (CX off, oscillator off,
memory in self-refresh) only if no device on it holds a clock, a power domain or a bus. It
does, 86 to 93 % of the time; the rest is the 5 s rhythm of the charger firmware
(`docs/windows-answers-2026-12-27.md`). So nothing on the chip blocks deep sleep for good.

That counter says nothing about parts beside the chip, which have their own supplies:

| Device | Asleep | Awake again |
| --- | --- | --- |
| SSD | shut down completely, link off. HP's ACPI asks Windows for the same (`StorageD3Enable`) | 72 of 72 starts in one boot, no error |
| Wi-Fi | until now off; from `-38` on with its firmware asleep and the link off, woken by its WAKE# line | off: 11 of 60 first starts failed, a retry worked. On: no failed start in 36 sleeps, but one sleep after which Wi-Fi did not come back |
| Display, GPU | off | always |
| USB, all four controllers | the chip sleeps, so they do not block it. The kernel notes "HS-PHY not in L2" for each | storage and camera come back; USB devices are reset |
| Speakers, headset codec, audio DSP | amplifiers and DSP asleep | the DSP stopped answering once in about 180 sleeps on `-36`, never on `-37` |
| Touchpad, touchscreen, keyboard | sleeping, may wake the laptop | always; the keyboard needs a held key |
| Embedded controller, charger | standby | always; the charger firmware is the 5 s rhythm |

In the longest log no driver reported a failed suspend or resume except Wi-Fi.

## Awake

| Item | State |
| --- | --- |
| SSD and Wi-Fi link: L1 and L1.2 | switched on by the driver, seen on in Linux on `-34`. **How often the links really enter them, and whether they still do after a sleep, was never measured** |
| SSD: its own power states | Linux's default allows them (up to 100 ms to wake). Not read on this laptop |
| USB controllers | **always on, also with nothing plugged in.** The driver forbids runtime sleep by default. Windows lets them sleep. `usb2` alone was about 1 W on `-34`, with the stick in it |
| GPU, video, cameras, unused DisplayPort | off when unused |
| Whole chip idle while awake | reached, but 2 s of the first 74 s after a boot is all there is on record |

## Changing the link's speed

- The links stay at the highest speed both ends know: SSD PCIe 4.0 x4, Wi-Fi 3.0 x1. The SSD
  comes back at that speed after every sleep.
- **Windows does the same.** It reports the SSD at PCIe 4.0 x4 while idle and while reading
  (14 samples), and HP's power tables describe that link only as on or off, with no lower
  speeds. Nothing about link speeds was found in Windows' SSD driver. To save power it lets
  the link sleep: its power plan has link power saving at the maximum.
- qcom-next has a patch series that slows the SSD's link down when idle and up again under
  load. It is **left out since `-22`**: going back up failed every one to two seconds and
  stopped all disk access each time, and it does not know about sleep.
- It would save little if L1.2 works, because the link is then off when idle whatever its
  speed. That makes the L1.2 count the number to look at first.

## Next

`check-idle.sh` reads all of the above in one minute. `test-38.sh` runs it before and after the
sleeps; it also runs on `-37`. Depending on it:

- a link that never enters L1.2, or no longer does after a sleep: a fault to fix;
- USB: let empty controllers sleep, tried with care, because plugging something in must
  still wake them.
