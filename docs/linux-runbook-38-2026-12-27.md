# Linux runbook for kernel -38, December 27, 2026

What changed and why: `docs/kernel-38-review-2026-12-27.md`. The power question:
`docs/power-comparison-2026-12-27.md`.

There is one full device tree now. Boot **"Ubuntu on SSD"** for everything. "Previous kernel"
boots `-37`; the fallback entry stays.

## 1. Install

In Linux, from `glymur-tools/kernels/` on the stick, as your normal user:

    bash install-from-usb.sh

Then restart into "Ubuntu on SSD".

## 2. Test

One command. It does what is left, and can be stopped and repeated at any time:

    sudo bash ~/test-38.sh

| Step | What you do |
| --- | --- |
| `idle` | nothing, 1 minute, hands off; best on battery |
| `cpu` | nothing, 1 minute |
| `dp` | connect the monitor to each USB-C port, listen for a quiet tone, pull the cable while it plays |
| `headset` | plug a headset in and pull it out, twice; speak into it for 4 s if asked |
| `video` | nothing, 2 minutes |
| `sleep` | three sleeps ended with a held key; the lid closed for 2 minutes; then 10 minutes on battery with **nothing on USB, not even the boot stick** |
| `idle2` | nothing, 1 minute: the same check after the sleeps |
| `key` | sleep for a minute, then press one key once and hold it for half a second |
| `power` | on battery, nothing plugged in, hands off for 4 minutes; the screen goes dark and bright, Wi-Fi goes off and on |
| `connected` | on battery, **everything plugged in**; then close the lid for 5 minutes |

- `--status` shows what is left, `--again STEP` repeats one step.
- `cpu` and `headset` are expected to fail. They record what the next kernel needs.
- The numbers to look at: "CXSD" in `sleep` should rise from 93 % to more than 99 %, and the
  power fall from 0.6 W towards 0.2 W.

## 3. The same on Windows

For the comparison, on battery, from the repository in PowerShell:

    powershell -ExecutionPolicy Bypass -File scripts\windows\power-profile.ps1

Then plug everything in, close the lid for 5 minutes, open it, and run:

    powershell -ExecutionPolicy Bypass -File scripts\windows\power-profile.ps1 -Connected

## 4. The GPU monitor

From a terminal of the desktop, hands off while each runs:

    sudo python3 ~/check-adrenotop.py
    sudo python3 ~/check-adrenotop.py --video
    sudo python3 ~/check-adrenotop.py --idle

About 1, 2.5 and 2 minutes; minimise all windows for the last one.

**A look by hand,** two minutes. Do not press `k` and `y` on anything you did not start
yourself.

1. `sudo adrenotop`: `gnome-shell` has the desktop's memory, `systemd` none. "Video" changes
   while you play a video. `s` and `S` change the sorting, the arrows move through the list,
   `h` shows the help, `q` leaves the terminal clean.
2. `adrenotop` without `sudo`: `gnome-shell` still has its memory, power is "-".
3. If convenient, in a text console (Ctrl+Alt+F3, back with Ctrl+Alt+F2): `adrenotop` is
   readable in plain characters, and `q` leaves it clean.

**One sleep with it recording,** after `test-38.sh` is done with its own sleeps. In a terminal:

    sudo sh -c 'adrenotop -l -d 10 > /var/log/glymur/adrenotop-sleep.json'

Close the lid for a minute, open it, wait 10 s, then press Ctrl+C. The file goes into the
archive below. It is read later: right after the wake no load above 100 %, no power far
above 12.5 W, and values that move again. It holds the command lines of your programs, so it
stays private like the rest.

## 5. One boot of linux-next

The device tree cannot be offered to the kernel before it has run on a plain kernel. The
installer puts one next to the others (`-n3`). Boot **"Ubuntu on SSD: linux-next, upstream
device tree (test)"** once, log in if it comes up, wait two minutes, and restart into "Ubuntu
on SSD". If the screen stays dark for two minutes, hold the power button; that is a result too.

## 6. Collect the logs

With the boot stick plugged in:

    sudo bash ~/collect-logs.sh

**Keep the archive private;** do not push it.

## 7. Please note down

- Pops: does the end of a sound still pop in normal use? Do not provoke one.
- Does the laptop wake by itself with the lid closed?
- With everything plugged in: is anything missing after the sleep, and does the monitor come
  back?

## If something goes wrong

- **Wi-Fi wakes the laptop by itself, or is gone after a sleep:** delete
  `/etc/NetworkManager/conf.d/90-glymur-wowlan.conf` and restart. Waking is slower again.
- **No sound at all:** the sound card now waits for the display driver. Collect the logs, then
  boot "Ubuntu on SSD: previous kernel".
- **It does not start:** hold the power button and boot "previous kernel" or the fallback.
- **It hangs in `connected`:** hold the power button and run the command again; it records it.
