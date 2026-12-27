# Linux runbook for kernel -39, December 27, 2026

What changed: `docs/kernel-39-2026-12-27.md`. The two sleeps still missing from
`docs/linux-runbook-39-prep-2026-12-27.md` are part of this one; skip that runbook's rest.

## 1. Install

In Linux, from `glymur-tools/kernels/` on the stick, as your normal user:

    bash install-from-usb.sh

Then restart into "Ubuntu on SSD". "Previous kernel" boots `-38`.

## 2. Test

One command. It goes on where it stopped; `--status` shows what is left, `--again STEP` repeats a step.

    sudo bash ~/test-39.sh

| Step | What you do | Good is |
| --- | --- | --- |
| `leak` | save your work, no headset; 1 minute | the DSP survives 40 rounds; `-38` would not survive about 13 |
| `cpu` | nothing, 1 minute | the CPU follows the speeds asked for |
| `heat` | charger out, laptop on a table; 2 minutes of full load | slows down at about 86 C, never above 95 C |
| `ssd` | nothing, 1 minute | shows whether the SSD's deepest link state can be had |
| `headset` | plug a headset in and out twice, listen, speak | jack seen both ways, sound and microphone work |
| `sleep` | on battery, nothing plugged in, lid closed **for at least an hour, best overnight** | near Windows' 0.2 W; not ended by Wi-Fi; sound works afterwards |
| `connected` | on battery, everything plugged in **except the phone**, lid **open**; after 10 minutes hold one key for half a second | all devices back, no errors |

- `heat` stops by itself at 100 C.
- If the laptop is slow, hot or unstable: add `qcom_pdp_cpufreq.enable=0` at the boot menu (`e`, end of the
  `linux` line, Ctrl+X). The CPU then runs as on `-38`.
- **Sound is on during `sleep` this time**, as in daily use.

Then plug in the boot stick:

    sudo bash ~/collect-logs.sh

## 3. Fedora

The card has its own guide: `docs/fedora-card-2026-12-27.md`. Test `-39` on Ubuntu first: Fedora uses the
same kernel.
