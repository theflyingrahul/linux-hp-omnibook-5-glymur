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

## 2. What is new, 15 minutes

    sudo bash ~/test-41.sh

| Step | You do | It decides |
| --- | --- | --- |
| `record` | plug the headset in, hands off | whether recordings are still empty; if so it tries two settings of HP's by hand |
| `sides` | hold the **left** earpiece on the laptop's microphone for about two minutes, not on your ear | which side it hears, and which of twelve ways of starting the port keeps it steady. **No fix is expected here:** it looks for one |
| `clean` | count the pops in 45 seconds of a quiet tone | whether playback is clean. On Windows this headset pops, so HP's settings count only if they are clean too |
| `jack` | headset in and out, twice | whether a plug is noticed while the codec sleeps |
| `usb` | the receiver three times, then the stick | whether the USB-A port works without any help |
| `sleep` | the lid closed for two minutes | that everything still works after a sleep |

To find the microphone in `sides`, move the earpiece slowly until the line on the screen stays at L or R. If that does not work,
the test goes on by ear.

The tones are quiet and only in the headset. It goes on where it stopped if you run it again; `--again sides` repeats one step.

`jack` listens on the wire only during the test. If that wire wakes the bus by itself, it says so and switches the listening off.

## 3. Waking at a set time, 3 minutes

    sudo bash ~/test-wake-timer.sh

Leave the laptop alone when the screen goes dark: it should come back by itself after a minute. If it does not within two
minutes, press a key. It loads a small driver into `-41` for this test only ([why](../notes/docs/wake-timer-2027-01-02.md)).

If it fails: on battery, close the lid, wait a minute, plug the charger in and leave the lid closed. Does the laptop wake by itself
(power light steady, not breathing)? That tells where it goes wrong.

## 4. A night with Wi-Fi off, optional

This measures the average power of a sleep. Linux took about 0.42 W with Wi-Fi connected, Windows takes 0.23 W. Later in a sleep Windows
disconnects Wi-Fi and takes 0.15 W ([measurements](../notes/docs/sleep-power-windows-2027-01-02.md)). On battery, the
stick and everything else unplugged, Wi-Fi off in the menu:

    sudo python3 ~/record-sleeps.py

Close the lid, open it in the morning, and switch Wi-Fi on again. Half an hour already tells something: if step 3 passed,
`sudo bash ~/test-wake-timer.sh 30` sleeps that long by itself and prints the power.

## 5. Logs

With the stick in:

    sudo bash ~/collect-logs.sh

Left from the last runbook, whenever there is time: the upstream device tree without the clock options
(`notes/docs/linux-runbook-2027-01-01.md`, step 6).
