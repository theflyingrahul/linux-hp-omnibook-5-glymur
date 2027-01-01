# Linux runbook, December 29, 2026: the USB-A repeater, the headset, adrenotop

Kernel `-39` stays; it gets a new device tree. About 15 minutes, 10 more for adrenotop. Needed: the boot stick, the
mouse with its USB receiver, the headset. What changed and why: `notes/docs/usb-a-repeater-test-2026-12-29.md`.

## 1. Install

In the normal Ubuntu, with the stick in:

    bash "/media/$USER/UBUNTU 26_0/glymur-tools/kernels/install-from-usb.sh"

It should say `Fallback: vmlinuz-7.4.0-glymur-39 with dtbs/7.4.0-glymur-39/qcom`. That is what runs today. If it says
`No good start recorded` or names something else, stop here and send me the output.

Restart into **Ubuntu on SSD**. The menu is shorter now: "previous kernel", "minimal device tree" and the
USB-A probe are gone, and **"Ubuntu on SSD: fallback"** is new.

**If it does not start,** or the screen stays dark for two minutes: hold the power button, choose the fallback, and
run step 6. That is a result too.

## 2. The USB-A port, 3 minutes

    sudo bash ~/test-usb-a-repeater.sh

It asks for the receiver three times, then for the stick. Both go straight into the USB-A port, no hub.

| Result | Means |
| --- | --- |
| `PASS: works with the repeater described` | solved; the same goes into the upstream device tree |
| `PASS with HP's settings` | the chip needs HP's register values, so a small driver has to write them |
| `FAIL` | the repeater was not the reason, or not the only one |
| `STOPPED` | the wrong boot entry or a missing part; it says which |

## 3. The headset, 5 minutes

Close everything that plays sound. Keep the headset off your ears for the first tone.

    sudo bash ~/test-39-follow-up.sh --headset

It asks for the headset in and out four times, plays left and right four times, then records 24 times by itself.
For the last part, `CAUSE FOUND` means the empty recordings come from the second channel having no source.

## 4. adrenotop, 10 minutes, if there is time

    sudo python3 ~/check-adrenotop.py            # 1 minute
    sudo python3 ~/check-adrenotop.py --video    # 2.5 minutes, no other video
    sudo python3 ~/check-adrenotop.py --idle     # 2 minutes, all windows minimised, hands off

If the last one says it is too busy, run it once more with the screen locked and dark.

**One short sleep with it recording,** not one whose power is measured:

    sudo sh -c 'adrenotop -l -d 10 > /var/log/glymur/adrenotop-sleep.json'

Close the lid for a minute, open it, wait 10 s, press Ctrl+C. The file holds the command lines of your programs, so it
stays private.

**By hand,** unless done on `-38` already: in `sudo adrenotop` the keys `s`, `S`, the arrows, `h` and `q`; once without
`sudo`; in a text console (Ctrl+Alt+F3, back with Ctrl+Alt+F2). Do not press `k` and `y` on anything you did not start.

## 5. The upstream device tree without the clock options, 10 minutes, if there is time

Added on 2027-01-01. HP's secure firmware probably needs two clocks that Linux switches off when nothing in the device
tree uses them: on two Zenbooks with the same chip family, saving a UEFI setting failed until they were protected. Our
menu always passed `clk_ignore_unused`, which keeps every clock on and hides this. The linux-next entry no longer does.

Once, in Ubuntu, from `glymur-tools/board-v2/` on the stick:

    sudo bash test-board-v2.sh install

Restart into **"Ubuntu on SSD: linux-next, upstream device tree (test)"**, then:

    sudo bash ~/test-board-v2.sh uefi

It stores one test variable, reads it back and deletes it, in a few seconds.

| Result | Means |
| --- | --- |
| `PASS: written, with the two clocks` | version 2 is right in this respect |
| `FAIL: not written, with the two clocks` | HP's firmware needs something else too |
| no start, or a dark screen for two minutes | Linux switches off something the laptop needs; hold the power button, start "Ubuntu on SSD", and say so |

While you are there, two minutes of use: screen off and on, Wi-Fi, sound, a USB stick in each port, one short sleep.
This kernel has no EC and no Bluetooth; that is right.

**To know whether the clocks are needed at all,** run `sudo bash ~/test-board-v2.sh restore`, restart into the same
entry and run `uefi` again. `FAIL: not written, without the two clocks` proves it, and is worth telling the kernel
developers.

Afterwards: `sudo bash ~/test-board-v2.sh restore`, unless you just did, and start "Ubuntu on SSD" again.

## 6. Logs

With the stick in:

    sudo bash ~/collect-logs.sh

Then use the laptop as usual, with sleeps, and note anything that is worse than before.
