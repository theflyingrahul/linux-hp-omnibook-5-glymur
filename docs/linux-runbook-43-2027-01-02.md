# Linux runbook, January 2, 2027: kernel `-43`

About 35 minutes, and a night if you like. Needed: the boot stick, the charger, the headset, the mouse with its USB receiver.
It replaces `-41` and `-42`, which were never started. What is in the kernel: `notes/docs/kernel-43-2027-01-02.md`.

## 1. Install, 5 minutes

In Windows, eject the stick before you restart. Then in the normal Ubuntu, with the stick in:

    bash "/media/$USER/UBUNTU 26_0/glymur-tools/kernels/install-from-usb.sh"

It should say `Fallback: vmlinuz-7.4.0-glymur-40 with dtbs/7.4.0-glymur-40/qcom`, which is what runs today. If it names anything
else, stop here and send me the output. In your checkout of the repository:

    git pull
    git submodule update --init

Restart into **Ubuntu on SSD**. If it does not start, or the screen stays dark for two minutes, hold the power button and choose
**"Ubuntu on SSD: fallback"**. If only the desktop looks broken, press Ctrl+Alt+F3, log in and run
`sudo mesa-glymur-run --system off`: that goes back to Ubuntu's Mesa.

## 2. The test, 30 minutes

    sudo bash ~/test-43.sh

It goes on where it stopped if you run it again; `--again STEP` repeats one step, `--status` shows them all.

| Step | You do | It decides |
| --- | --- | --- |
| `new` | nothing | HP's own boot logo, the clock, the new Mesa, the low-battery warning, the deep processor state |
| `charge` | charger in, battery below 75 % | whether charging can be paused and goes on again |
| `timer` | leave it alone when the screen goes dark | whether the laptop can wake itself at a set time. Asleep for more than two minutes: press a key |
| `video` | close browsers and players | whether Qualcomm's newer video firmware works without our trick |
| `record` | headset in, hands off | whether recordings are still empty |
| `sides` | hold the **left** earpiece on the laptop's microphone for two minutes, not on your ear | what keeps left and right steady. **No fix is expected here:** it looks for one |
| `clean` | count the pops in 45 seconds of a quiet tone | whether playback is clean |
| `jack` | headset in and out, twice | whether a plug is noticed while the codec sleeps |
| `usb` | the receiver three times, then the stick | whether the USB-A port works without any help |
| `sleep` | the lid closed for two minutes | that everything still works after a sleep |

To find the microphone in `sides`, move the earpiece slowly until the line on the screen stays at L or R. If that does not work,
the test goes on by ear. The tones are quiet and only in the headset.

If `video` fails, HP's firmware comes back with

    cd /usr/lib/firmware/updates/qcom/glymur/hp/omnibook-5-16-bf1xxx && sudo cp qcvss8480-hp.mbn qcvss8480.mbn

and a restart.

## 3. Wi-Fi data, 4 minutes, optional

    sudo bash ~/test-wifi-board.sh

It compares HP's Wi-Fi data with the public data that now has an entry for this laptop. Wi-Fi drops a few times.

## 4. A night with Wi-Fi off, optional

This measures the average power of a sleep. Linux took about 0.42 W with Wi-Fi connected, Windows takes 0.23 W. Later in a sleep Windows
disconnects Wi-Fi and takes 0.15 W ([measurements](../notes/docs/sleep-power-windows-2027-01-02.md)). On battery, the
stick and everything else unplugged, Wi-Fi off in the menu:

    sudo python3 ~/record-sleeps.py

Close the lid, open it in the morning, and switch Wi-Fi on again. If `timer` passed, `sudo bash ~/test-wake-timer.sh 30` sleeps half
an hour by itself and prints the power.

## 5. The low-battery warning, optional, only if it suits you

With the battery at 3 or 4 %, your work saved and the charger out, close the lid. At 2 % the laptop should wake by itself and shut down in
order. Without the change it would lose its power at 0 %. It takes two to four hours. The step `new` shows two lines about it: the alert
level should be about 1,178 mWh, and the desktop should answer `PowerOff`. If it says anything else, leave this step out and send me the line.

## 6. Logs

With the stick in:

    sudo bash ~/collect-logs.sh

Left from an earlier runbook, whenever there is time: the upstream device tree without the clock options
(`notes/docs/linux-runbook-2027-01-01.md`, step 6).
