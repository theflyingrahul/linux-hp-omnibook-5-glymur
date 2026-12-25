# Linux runbook for kernel -35, December 25, 2026

`-35` is `-34` on the same base (`8f886faff6c7`) with three more patches and
one new memory area in the device tree (`patches/README.md`):

- **Wi-Fi:** the retry after a failed firmware start in resume writes the
  chip's node ID again (`backports/0130`).
- **DisplayPort:** the interrupt storm after unplugging a monitor should be gone
  (`upstream/qcom-next/0016`). The internal panel's controller can now switch
  off while the screen is blank, which it did not do before.
- **Freezes:** the kernel log also goes to 2 MiB of RAM (`ramoops`), and the next
  boot moves it to `/var/lib/systemd/pstore`.

## What the log in RAM can and cannot do

EFI variables cannot take a crash log on this laptop
(`docs/runbook-results-31-2026-12-17.md`), so RAM is what is left. Nobody has
tried whether it works here. Three things can lose it:

1. **Holding the power button** probably cuts the RAM's power. A frozen sleep
   has only ever been ended that way, so for that freeze this may not help.
2. **The firmware may clear the RAM after a reset.** Ubuntu's configuration, and
   so our kernel, asks for that at every start, so that nobody can read secrets
   out of the RAM of a stolen laptop. `check-suspend.sh` prints whether HP's
   firmware takes such requests. `--keep-ram` withdraws the request until the
   next boot.
3. **Another system in between.** Boot Linux, not Windows, after a freeze.

If the log does not outlive a power-off, the next idea is the SoC's watchdog,
which would reset a frozen laptop by itself. It stops in suspend today.

## Install

The kit is not on the stick yet. Once it is, from `glymur-tools/kernels/`:

    bash install-from-usb.sh

Reboot into **"Ubuntu on SSD"**. "Ubuntu on SSD: previous kernel" boots `-34`.

If the screen stays dark after a blank, press Ctrl+Alt+F3 and Ctrl+Alt+F2. If it
stays dark, restart into the previous kernel and save
`journalctl -b -1 -k > ~/k35-dark.txt`.

## Test

    sudo bash ~/test-35.sh --keep-ram

Leave `--keep-ram` out to keep the RAM protection on; the log is then probably
lost. The command goes through what is left, on the daily device tree:

| Step | What you do |
| --- | --- |
| `panel` | nothing; the screen goes dark three times |
| `monitor` | plug in the hub with the monitor, press Enter, unplug it, press Enter |
| `suspend` | unplug monitor and phone. Press a key in each of three sleeps, then close the lid for 2 minutes |
| `ramlog` | let it restart into Linux and run the command once more |

If a sleep freezes: hold the power button, start Linux again and run the same
command. It records the freeze and says whether the log was still in RAM.

**Pass for Wi-Fi:** the chip failed on 2 of 7 resumes, so a run without a failure
proves nothing. Look for `failed to start mhi in resume` in the log. If a
`chip_id` line follows it and Wi-Fi works, the patch did it.

Suspend stays masked unless everything passes with
`sudo bash ~/check-suspend.sh --drain`.

## Separate: the TPM

Start Windows once and see that it does not ask for the BitLocker recovery key.
Then, in a boot with no other test before it: `sudo bash ~/check-tpm-read.sh`.
