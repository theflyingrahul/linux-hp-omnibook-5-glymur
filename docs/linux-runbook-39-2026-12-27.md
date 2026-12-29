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

### Run the follow-up checks from the boot stick

Boot the normal **Ubuntu on SSD** entry. With the Ubuntu stick mounted, run
the complete suite from your home directory so you can eject the stick for
the suspend test:

```bash
cd "$HOME"
sudo bash "/media/$USER/UBUNTU 26_0/glymur-tools/follow-up-39/test-39-follow-up.sh" --all
```

The script records Bluetooth UART and NVMe state, then measures CPU boost
and thermals, checks headset wake, stereo order and capture, and records a
lid-close battery suspend. It prompts for the physical steps. Its helpers
run from RAM so the stick can be unplugged for suspend. Reinsert the stick
when prompted and the script copies the results beside itself. The original
logs are in `/var/log/glymur/follow-up-*`.

Run without `--all` to choose which checks to run, or use `--cpu`,
`--headset`, `--sleep`, or `--inventory` to run one check. `--headset` also
works on `-38` for the comparison and copies the logs to the same stick.

The USB-A repeater has its own test now:
[USB-A repeater test](usb-a-repeater-test-2026-12-29.md).

### Isolate headset jack notifications

The `headset` step reads audio controls and dumps SoundWire registers, which
can resume the codec and deliver a queued jack event before the check. Run
these two trials with the same headset and no streams playing or recording.
Leave the power settings as you found them when done.

1. Identify the WCD9378 under `/sys/bus/soundwire/devices/` by `0217:0110` and
    the controller under `/sys/bus/platform/devices/7630000.soundwire/`.
    Record their `power/control` and `power/runtime_status` values. Find the
    HP card number in `/proc/asound/cards` and start `alsactl monitor hw:CARD`
    in another terminal. This subscribes to control notifications without
    reading their values.
2. With runtime PM set to `auto` on both devices, wait until both report
    `suspended`. Plug in the headset and watch for `Headphone Jack` and
    `Mic Jack` notifications and a change to `runtime_status`. Repeat for
    unplug after both suspend again. Wait at least two seconds after each
    transition before reading codec controls or SoundWire debugfs. If the
    event is missing, record that first, then read `GE 35 Detected Mode`
    with `amixer -D hw:CARD cget 'name=GE 35 Detected Mode'` and see whether
    notifications arrive as the bus resumes.
3. Set the codec's `power/control` to `on` with `sudo tee` and verify that
    both devices remain `active` before trying the same plug and unplug.
    If the controller stays suspended, set its `power/control` to `on` for
    this trial as well. Restore the original settings when finished.

If events arrive only with the bus running, the runtime wake path is the
problem to pursue. If they still fail while both devices are active, check
the `GE 35 Detected Mode` IRQ count in `/proc/interrupts` separately from
ALSA notifications. Test the microphone and stereo ordering only after
the jack state has settled. See [the headset findings](runbook-results-39-2026-12-27.md#the-headset).

**What is still open after `-39`'s first tests**, the headset, the USB-A port and adrenotop, has a newer runbook:
`docs/linux-runbook-2026-12-29.md`.

## 3. Fedora

The card has its own guide: `docs/fedora-card-2026-12-27.md`. Test `-39` on Ubuntu first: Fedora uses the
same kernel.
