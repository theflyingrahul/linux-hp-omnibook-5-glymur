# Linux runbook, January 1, 2027, evening: kernel `-41`, the headset and the USB-A port

About 20 minutes, and a night if you like. Needed: the boot stick, the headset, the mouse with its USB receiver. What is in the
kernel: `notes/docs/kernel-41-2027-01-01.md`.

## 1. Install, 5 minutes

In Windows, eject the stick before you restart. Then in the normal Ubuntu, with the stick in:

    bash "/media/$USER/UBUNTU 26_0/glymur-tools/kernels/install-from-usb.sh"

It should say `Fallback: vmlinuz-7.4.0-glymur-40 with dtbs/7.4.0-glymur-40/qcom`, which is what runs today. If it names anything
else, stop here and send me the output. In your checkout of the repository:

    git pull
    git submodule update --init

Restart into **Ubuntu on SSD**. If it does not start, or the screen stays dark for two minutes, hold the power button and choose
**"Ubuntu on SSD: fallback"**.

**If only the sound is broken,** the rest can still be tested: run step 2 with the other steps and say so.

## 2. What is new, 14 minutes

    sudo bash ~/test-41.sh

| Step | You do | It decides |
| --- | --- | --- |
| `record` | plug the headset in, hands off | whether recordings are still empty; if so it tries two settings of HP's by hand |
| `sides` | type which ear you hear, six letters | whether left stays left. **No fix is expected here:** it looks for the setting that matters |
| `clean` | count the pops in 45 seconds of a quiet tone | whether playback is clean. On Windows this headset pops, so HP's settings count only if they are clean too |
| `jack` | headset in and out, twice | whether a plug is noticed while the codec sleeps |
| `usb` | the receiver three times, then the stick | whether the USB-A port works without any help |
| `sleep` | the lid closed for two minutes | that everything still works after a sleep |

The tones are quiet and only in the headset. It goes on where it stopped if you run it again; `--again sides` repeats one step.

`jack` listens on the wire only during the test. If that wire wakes the bus by itself, it says so and switches the listening off.

## 3. A night with Wi-Fi off, optional

Windows does not let Wi-Fi wake the laptop, Linux does. That may be most of the 0.2 W that Linux uses more asleep. On battery, the
stick and everything else unplugged, Wi-Fi off in the menu:

    sudo python3 ~/record-sleeps.py

Close the lid, open it in the morning, and switch Wi-Fi on again. Half an hour already tells something.

## 4. Logs

With the stick in:

    sudo bash ~/collect-logs.sh

Left from the last runbook, whenever there is time: the upstream device tree without the clock options
(`notes/docs/linux-runbook-2027-01-01.md`, step 6).
