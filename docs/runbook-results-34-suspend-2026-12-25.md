# Suspend on -34: Wi-Fi Breaks, Then the Laptop Freezes, December 25, 2026

`7.4.0-glymur-34`, daily device tree, on battery. Logs:
`captures/2026-12-25-k34/suspend/`. **Suspend stays masked.**

## What happened

| Step | Result |
| --- | --- |
| Practice round 1 (drivers only, no sleep) | right, 2.1 s |
| Practice round 2 | Wi-Fi firmware did not start, twice; resume took 11.7 s; the driver then reported "recovered", but Wi-Fi was gone |
| Rounds 3 to 5 | drivers right, Wi-Fi not connected |
| Sleep 1 | 4.6 s, ended by the lid line; Wi-Fi joined again; the boot stick's port failed (`error -71`) |
| Sleep 2 | the first try to sleep was given up after 20 s, because the USB hub worker was busy with that port; then 518 s asleep, deepest state reached, 0.8 W on average; **the resume took 27 s** |
| Sleep 3 | the log ends at `PM: suspend entry`; the owner found the LED breathing and no reaction, and switched off |

## The two Wi-Fi faults

The chip sometimes stays in its boot loader on resume (`no mission mode in
resume: ee 0, device ee 1`): 2 of 7 resumes. Our patches `0128` and `0129` kept
the wait short, their first run on hardware, but do not repair Wi-Fi:

1. **Round 2, both tries fail.** The later recovery starts the chip, but
   mac80211 has already failed its resume (`-108`) and closed the interface.
   Nothing opened it again. This round suspends without telling
   NetworkManager, so that may be the test and not the driver: after sleep 2,
   a real one, Wi-Fi starts repeat in the log. From `-35` on,
   `check-suspend.sh` turns Wi-Fi off and on once in this case.
2. **Sleep 2, the second try works.** The firmware reaches mission mode, but
   `ath12k_core_resume()` then waits 20 s for a restart that never completes
   (`timeout while waiting for restart complete`, `-110`). After that every
   command to the firmware times out (`wmi command 16387 timeout`). This wait
   is most of the 27 s.

**Likely cause of the second, found on Windows the same day:** our own `0128`.
A normal start writes the QRTR node ID to a chip register after each reset, and
the driver looks for the firmware's QMI service under that ID. The retry resets
the chip again but does not write the ID. For it: the firmware file has the
feature (flags `0x03`; the same version as in the log), no `chip_id` line
follows the second try, and in round 2 the later recovery, which goes through
the full start, did get QMI. Not proven: that the reset clears the register.
`backports/0130` writes it again; compiled, not booted.

In exactly these two resumes the EC's first I2C transfer failed as well
(`geni_i2c a84000.i2c: DMA txn failed:3`, `GPI transfer failed: -5`). Whether
the two are related is open.

## The freeze

The owner waited about 2 to 3 minutes (from memory) before switching off. The
known Wi-Fi waits add up to about 30 s in one resume (27 s in sleep 2), so this
was most likely a real freeze and not a slow wake. That also speaks against the
idea in `suspend-review-2026-12-25.md`, section 3, that the freezes were only
the long Wi-Fi wait; a wait without a limit in the broken driver is not ruled
out. The LED still breathed, so the laptop probably hung on the way into sleep
or before the resume was finished; which of the two is not known.

Not explained: kernel messages of a sleep reach the disk only after it. What was
different from the two sleeps that worked:

- Wi-Fi's firmware was not answering when the sleep began;
- an iPhone was plugged into a USB-C port and in use as a network adapter 3 s
  before it.

Neither is shown to be the cause. The freezes on `-21`, `-26` and `-31` were on
battery too. This sleep was not meant to be long, so the length is not needed
for a freeze.

## The slow boot afterwards

The next boot stood still from second 2 to 69: the SanDisk stick was reset again
and again while its partitions were read, and it went on when the stick was
pulled out. This is the known fault of the right USB-A port (`error -71`, also
at cold boots on `-18`, `-21` and `-30`). It did not stop after plugging it in
again. Stick or port is not decided.

## Next

1. Boot `backports/0130` (in `-35`). If a second try that works still ends in
   the 20 s wait, the cause is another one. Compare with Julius Bairaktaris'
   two posted patches then.
2. `ramoops` and `PSTORE_CONSOLE`, to see where a freeze stops (in `-35`; its
   limits: `docs/linux-runbook-35-2026-12-25.md`).
3. A sleep test with Wi-Fi's driver unloaded and nothing on USB-C. If it does
   not freeze over several sleeps, Wi-Fi is the suspect.
4. The stick in another port, or another stick in this port.
5. Until then, boot without waiting for a removable disk.
