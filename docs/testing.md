# Testing

## The current runbook

[`linux-runbook-41-2027-01-01.md`](linux-runbook-41-2027-01-01.md) is what should be tested next, step by step. Older ones are in the
[lab notes](../notes/INDEX.md#runbooks).

## Everyday checks

The installer puts these scripts into your home folder; the sources are in
[`scripts/linux/glymur-ssd/`](../scripts/linux/glymur-ssd/README.md), with a description of each. Most need `sudo`. They end with
`PASS` or `FAIL` and write a log to `/var/log/glymur/`.

| Question | Script |
| --- | --- |
| Does every device have a driver? | `check-devices.sh` |
| USB ports | `check-usb.sh` |
| Fan, temperatures, hotkeys, lights | `check-ec.sh`, `check-hotkeys.sh` |
| GPU and Mesa | `check-mesa.sh`, `check-adrenotop.py` |
| External monitors | `check-display.sh` |
| Speakers and microphones | `check-audio.sh` |
| Headset | `test-39-follow-up.sh --headset` |
| Hardware video | `check-video-formats.py` |
| CPU speed | `check-cpu-clock.sh`, `check-cpu-boost.sh` |
| Sleep | `check-suspend.sh`, `record-sleeps.py` |
| Power use | `check-power.sh`, `check-idle.sh` |
| Clock | `check-rtc.sh` |
| UEFI variables | `check-efivars-write.sh` |
| NPU | `check-npu-run.sh` |

Save your work before `check-suspend.sh` and before any test of a new kernel.

**Do not run** `ec-hotkey-flags.sh`, which changes a lasting setting in the EC, or anything that touches the crypto engine.

## What each start records

One minute after every start, two things happen by themselves:

- a report goes to `/var/log/glymur/boot-*.txt`;
- if the display, GPU, keyboard, touchpad, Wi-Fi, audio processor and battery work, apart from at most one of them, and
  nothing crashed, that kernel and device tree are remembered as good. The next installation makes them the menu's fallback.

## Collecting the logs

With the boot stick in:

    sudo bash ~/collect-logs.sh

The archive is private. To publish a single log, clean it first and read what the script lists at the end:

    scripts/linux/sanitize-capture.sh <file>

## Checks for the repository

    bash scripts/check-repo.sh

It checks the scripts' syntax, the links in the documentation, that the EC driver and its kernel patch are the same,
and that no file or commit message has an AI attribution line.
